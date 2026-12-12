-- Ordinary club race deadline fallback; no changes to championship, national, youth or AI selection rules.

-- Deadline-only fallback for accepted ordinary club races. No public client RPC.
CREATE OR REPLACE FUNCTION private.complete_regular_race_lineup_v1(p_entry_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $function$
DECLARE
  e record; prep public.race_preparations%rowtype;
  eligible uuid[]; chosen uuid[]; retained int; added int; target_count int;
  result jsonb; old_squad text:=current_setting('app.race_prep_participating_club_id',true);
  old_role text:=current_setting('request.jwt.claim.role',true);
  v_leader uuid;
BEGIN
  SELECT rte.*,r.name race_name,r.start_date::date starts,r.end_date::date ends,
         rr.min_riders_per_team min_riders,rr.max_riders_per_team max_riders,
         rr.rider_submission_deadline deadline,c.owner_user_id
  INTO e FROM public.race_team_entries rte JOIN public.races r ON r.id=rte.race_id
  JOIN public.race_entry_rules rr ON rr.race_id=rte.race_id
  JOIN public.clubs c ON c.id=rte.club_id
  WHERE rte.id=p_entry_id AND rte.status='accepted' AND rte.entry_source='user'
    AND NOT rte.is_ai_filler AND rte.missed_startlist_at IS NULL
    AND c.owner_user_id IS NOT NULL AND c.deleted_at IS NULL AND c.is_active
    AND c.club_type='main' AND r.category IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT')
    AND r.status IN ('scheduled','active')
  FOR UPDATE OF rte;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'mode','not_applicable'); END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||e.club_id::text,0));
  SELECT * INTO prep FROM public.race_preparations WHERE race_id=e.race_id AND club_id=e.club_id FOR UPDATE;
  IF prep.id IS NOT NULL AND (prep.status<>'draft' OR prep.startlist_status<>'draft' OR prep.finance_transaction_id IS NOT NULL) THEN
    RETURN jsonb_build_object('success',true,'mode','already_processed');
  END IF;
  IF e.min_riders IS NULL OR e.min_riders<1 OR e.max_riders<e.min_riders THEN RAISE EXCEPTION 'Invalid race lineup limits'; END IF;
  IF prep.id IS NOT NULL AND prep.participating_club_id<>e.participating_club_id THEN RAISE EXCEPTION 'Draft and accepted squad mismatch'; END IF;
  PERFORM public.race_prep_validate_participating_club_v1(e.club_id,e.participating_club_id);
  -- Eligibility is identical to normal selection, plus all overlapping participant entries.
  WITH blocked AS (
    SELECT resource_id FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) WHERE resource_type='rider'
  ), candidates AS (
    SELECT DISTINCT r.id
    FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id
    WHERE cr.club_id=e.participating_club_id AND lower(coalesce(r.availability_status,'fit')) IN ('fit','available','not_fully_fit')
      AND (r.unavailable_until IS NULL OR r.unavailable_until<e.starts)
      AND public.is_developing_rider_race_eligible_v1(r.id,e.participating_club_id,e.starts)
      AND NOT EXISTS (SELECT 1 FROM public.rider_health_cases h WHERE h.rider_id=r.id AND h.status IN ('active','recovering') AND h.selection_blocked)
      AND NOT EXISTS (SELECT 1 FROM blocked b WHERE b.resource_id=r.id)
      AND NOT EXISTS (SELECT 1 FROM public.race_participant_riders pr JOIN public.races other ON other.id=pr.race_id
        WHERE pr.rider_id=r.id AND pr.race_id<>e.race_id AND other.status NOT IN ('cancelled','canceled')
        AND other.start_date::date<=coalesce(e.ends,e.starts) AND coalesce(other.end_date::date,other.start_date::date)>=e.starts)
  ) SELECT coalesce(array_agg(id),'{}'::uuid[]) INTO eligible FROM candidates;
  IF cardinality(eligible)<e.min_riders THEN RETURN jsonb_build_object('success',false,'mode','insufficient_eligible_riders','eligible_count',cardinality(eligible)); END IF;
  SELECT coalesce(array_agg(rider_id ORDER BY start_number NULLS LAST,rider_id),'{}'::uuid[]) INTO chosen
  FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND rider_id=ANY(eligible);
  retained:=cardinality(chosen);
  IF retained>e.max_riders THEN RAISE EXCEPTION 'Existing eligible draft exceeds maximum'; END IF;
  target_count:=greatest(e.min_riders,retained);
  chosen:=chosen||ARRAY(SELECT id FROM unnest(eligible) AS x(id) WHERE NOT id=ANY(chosen) ORDER BY random() LIMIT (target_count-retained));
  added:=cardinality(chosen)-retained;
  IF prep.id IS NULL THEN
    INSERT INTO public.race_preparations(race_id,club_id,participating_club_id,race_team_entry_id,setup_window_opens_on,rider_submission_deadline_on,metadata)
    VALUES(e.race_id,e.club_id,e.participating_club_id,e.id,e.starts-15,e.deadline,jsonb_build_object('automatic_lineup',true))
    RETURNING * INTO prep;
  END IF;
  DELETE FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND NOT rider_id=ANY(chosen);
  INSERT INTO public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role,default_equipment_setup_id,availability_snapshot_json,rider_snapshot_json,metadata)
  SELECT prep.id,r.id,NULL,'selected',prep.default_equipment_setup_id,
    jsonb_build_object('availability_status',r.availability_status,'fatigue',r.fatigue,'unavailable_until',r.unavailable_until,'unavailable_reason',r.unavailable_reason),
    to_jsonb(r),jsonb_build_object('automatic_lineup',true,'draft_order',x.ord)
  FROM unnest(chosen) WITH ORDINALITY AS x(id,ord) JOIN public.riders r ON r.id=x.id
  WHERE NOT EXISTS(SELECT 1 FROM public.race_preparation_riders old WHERE old.race_preparation_id=prep.id AND old.rider_id=r.id);
  -- Preserve saved roles and start numbers. New rows get unused sequential numbers.
  WITH missing AS (SELECT id,row_number() OVER(ORDER BY coalesce((metadata->>'draft_order')::int,999),id) rn FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND start_number IS NULL),
  free_numbers AS (SELECT n,row_number() OVER(ORDER BY n) rn FROM generate_series(1,e.max_riders+100) n WHERE NOT EXISTS(SELECT 1 FROM public.race_preparation_riders x WHERE x.race_preparation_id=prep.id AND x.start_number=n))
  UPDATE public.race_preparation_riders r SET start_number=f.n FROM missing m JOIN free_numbers f USING(rn) WHERE r.id=m.id;
  IF NOT EXISTS(SELECT 1 FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND public.race_role_is_captain_v1(race_role)) THEN
    SELECT id INTO v_leader FROM public.race_preparation_riders WHERE race_preparation_id=prep.id ORDER BY start_number NULLS LAST,id LIMIT 1;
    UPDATE public.race_preparation_riders SET race_role='team_leader' WHERE id=v_leader;
  END IF;
  UPDATE public.race_preparations SET rider_count=cardinality(chosen),metadata=metadata||jsonb_build_object('automatic_lineup',true,'automatic_riders_added',added,'manager_riders_retained',retained) WHERE id=prep.id;
  -- This helper is invoker-only and executable by the privileged scheduler only.
  -- Reuse the normal quote, finance, stage-plan creation and participant sync.
  PERFORM set_config('app.race_prep_participating_club_id',e.participating_club_id::text,true);
  PERFORM set_config('request.jwt.claim.role','service_role',true);
  result:=public.submit_race_preparation_v1(e.race_id,e.club_id,'auto-deadline-finalise-'||prep.id::text);
  IF coalesce((result->>'success')::boolean,false) IS NOT TRUE THEN RAISE EXCEPTION 'Automatic submission unsuccessful'; END IF;
  PERFORM public.sync_submitted_race_preparation_to_participants_v1(prep.id);
  PERFORM set_config('request.jwt.claim.role',coalesce(old_role,''),true);
  PERFORM set_config('app.race_prep_participating_club_id',coalesce(old_squad,''),true);
  RETURN jsonb_build_object('success',true,'mode','automatic_lineup_submitted','added',added,'retained',retained,'rider_count',cardinality(chosen),'race_preparation_id',prep.id);
END;
$function$;
REVOKE ALL ON FUNCTION private.complete_regular_race_lineup_v1(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.complete_regular_race_lineup_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.notification_canonical_type_code_v2(p_type_code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case upper(btrim(coalesce(p_type_code,'')))
    when 'RACE_APPLICATION_WINDOW_OPEN' then null
    when 'RACE_APPLICATION_CLOSING_SOON' then null
    when 'RACE_PLAN_OPEN' then null
    when 'RACE_PLAN_NEEDS_ATTENTION' then 'RACE_PLAN_NEEDS_ATTENTION'
    when 'RACE_PLAN_FINALISED' then 'RACE_PLAN_FINALISED'
    when 'RACE_PLAN_DEADLINE_REMINDER' then 'RACE_PLAN_DEADLINE_REMINDER'
    when 'STAGE_PLANS_OPEN' then null
    when 'STAGE_PLAN_LOCK_REMINDER' then null
    when 'STAGE_PLAN_LOCKED' then null
    when 'STAGE_PLAN_MISSING_AT_LOCK' then null
    when 'STAGE_PLAN_MISSING_REMINDER' then null
    when 'RIDER_INJURED' then null
    when 'RIDER_SICK' then null
    when 'RIDER_NOT_FULLY_FIT' then null
    when 'RIDER_FIT_AGAIN' then null
    when 'RACE_SUPPLIES_LOW_STOCK' then 'RACE_SUPPLIES_LOW'
    when 'CLUB_LIQUIDATED_INSOLVENCY' then 'FINANCE_CLUB_LIQUIDATED'

    -- National Association / National Coach
    when 'NATIONAL_ASSOCIATION_ACTIVATED' then 'NATIONAL_ASSOCIATION_STATUS'
    when 'NATIONAL_COACH_ELECTION_OPEN' then 'NATIONAL_COACH_CANDIDATURE_OPEN'
    when 'NATIONAL_COACH_VOTING_OPEN' then 'NATIONAL_COACH_VOTING_REQUIRED'
    when 'NATIONAL_COACH_RUNOFF_OPEN' then 'NATIONAL_COACH_VOTING_REQUIRED'
    when 'NATIONAL_COACH_ELECTED' then 'NATIONAL_COACH_STATUS_CHANGED'
    when 'NATIONAL_COACH_POSITION_VACANT' then 'NATIONAL_COACH_STATUS_CHANGED'
    when 'NATIONAL_COACH_RESIGNED' then 'NATIONAL_COACH_STATUS_CHANGED'

    -- National Team
    when 'NATIONAL_TEAM_NEW_SELECTION_WINDOW' then 'NATIONAL_TEAM_SELECTION_WINDOW'
    when 'NATIONAL_TEAM_CALLUP_RECEIVED' then 'NATIONAL_TEAM_CALLUP_REQUIRED'
    when 'NATIONAL_TEAM_CALLUP_RESPONSE' then 'NATIONAL_TEAM_SQUAD_UPDATE'
    when 'NATIONAL_TEAM_SQUAD_CONFIRMED' then 'NATIONAL_TEAM_SQUAD_UPDATE'
    when 'NATIONAL_TEAM_DUTY_STARTED' then 'NATIONAL_TEAM_DUTY_UPDATE'
    when 'NATIONAL_TEAM_DUTY_COMPLETED' then 'NATIONAL_TEAM_DUTY_UPDATE'

    -- World Nations
    when 'NATIONS_QUALIFICATION_DRAW' then 'NATIONS_DRAW_NEXT_ROUND'
    when 'NATIONS_RACE_RESULT' then 'NATIONS_RACE_UPDATE'
    when 'NATIONS_ADVANCED' then 'NATIONS_RACE_UPDATE'
    when 'NATIONS_ELIMINATED' then 'NATIONS_RACE_UPDATE'
    when 'NATIONS_WORLD_FINAL_QUALIFIED' then 'NATIONS_RACE_UPDATE'
    when 'NATIONS_HOST_SELECTED' then 'NATIONS_FINAL_INFO'
    when 'NATIONS_FINAL_RESULT' then 'NATIONS_FINAL_RESULT_MERGED'
    when 'NATIONS_CHAMPION' then 'NATIONS_FINAL_RESULT_MERGED'

    -- National Championship + World Road Championship
    when 'NATIONAL_CHAMPIONSHIP_SELECTED' then 'CHAMPIONSHIP_PARTICIPATION_REQUIRED'
    when 'WORLD_ROAD_CHAMPIONSHIP_INVITATION' then 'CHAMPIONSHIP_PARTICIPATION_REQUIRED'
    when 'NATIONAL_CHAMPIONSHIP_QUALIFICATION_RESULT' then 'CHAMPIONSHIP_QUALIFICATION_UPDATE'
    when 'NATIONAL_CHAMPIONSHIP_QUALIFIED' then 'CHAMPIONSHIP_QUALIFICATION_UPDATE'
    when 'NATIONAL_CHAMPIONSHIP_FINAL_CONFIRMATION_REQUIRED' then 'CHAMPIONSHIP_FINAL_CONFIRMATION_REQUIRED'
    when 'WORLD_ROAD_CHAMPIONSHIP_FINAL_CONFIRMATION_REQUIRED' then 'CHAMPIONSHIP_FINAL_CONFIRMATION_REQUIRED'
    when 'NATIONAL_CHAMPIONSHIP_FINAL_RESULT' then 'CHAMPIONSHIP_RESULT'
    when 'NATIONAL_CHAMPION' then 'CHAMPIONSHIP_RESULT'
    when 'WORLD_ROAD_CHAMPIONSHIP_RESULT' then 'CHAMPIONSHIP_RESULT'
    when 'WORLD_ROAD_CHAMPION' then 'CHAMPIONSHIP_RESULT'

    else nullif(btrim(p_type_code),'')
  end;
$function$;
UPDATE public.notification_types SET is_active=true WHERE code IN ('RACE_PLAN_DEADLINE_REMINDER','RACE_PLAN_FINALISED','RACE_PLAN_NEEDS_ATTENTION');
UPDATE public.race_application_penalty_rules SET missed_startlist_score_delta=0,missed_startlist_cash=0,updated_at=now() WHERE race_class_code IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT');
CREATE OR REPLACE FUNCTION public.process_due_race_startlist_deadlines_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current_game_date date;
  v_current_game_at timestamp without time zone;
  v_row record;
  v_result jsonb;
  v_submit_result jsonb;
  v_processed jsonb := '[]'::jsonb;
  v_failed jsonb := '[]'::jsonb;
  v_owner_user_id uuid;
  v_regular boolean;
  v_reminder record;
  v_reminders integer:=0;
begin
  -- Both the notification scheduler and race watchdog call this routine.
  IF NOT pg_try_advisory_xact_lock(hashtextextended('automatic-race-lineup-deadline-processor',0)) THEN
    RETURN jsonb_build_object('success',true,'mode','already_running');
  END IF;
  v_current_game_date := public.get_current_game_date_date();
  v_current_game_at := public.get_current_game_timestamp()::timestamp without time zone;
  -- Dedicated once-per-entry reminder in the 24 game hours before the deadline.
  FOR v_reminder IN
    SELECT e.id,e.club_id,e.race_id,r.name,c.owner_user_id,
      coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp) deadline
    FROM public.race_team_entries e JOIN public.races r ON r.id=e.race_id
    JOIN public.race_entry_rules rr ON rr.race_id=r.id JOIN public.clubs c ON c.id=e.club_id
    LEFT JOIN public.race_preparations rp ON rp.race_id=e.race_id AND rp.club_id=e.club_id
    WHERE e.status='accepted' AND e.entry_source='user' AND NOT e.is_ai_filler AND e.missed_startlist_at IS NULL
      AND c.owner_user_id IS NOT NULL AND c.club_type='main' AND c.is_active AND c.deleted_at IS NULL
      AND r.category IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT')
      AND r.status IN ('scheduled','active') AND coalesce(rp.status,'draft')='draft'
      AND coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp)>v_current_game_at
      AND coalesce(rr.rider_submission_deadline_game_at,rr.rider_submission_deadline::date::timestamp)<=v_current_game_at+interval '24 hours'
  LOOP
    BEGIN
      PERFORM public.create_user_game_notification_v1(v_reminder.owner_user_id,'RACE_PLAN_DEADLINE_REMINDER','Rider selection deadline: '||v_reminder.name,
        'Submit your Race Plan before the deadline. If you forget, the game will select the minimum eligible riders automatically.',
        '/dashboard/race-preparation?tab=acceptedRaces&raceId='||v_reminder.race_id,
        jsonb_build_object('event_type','automatic_lineup_reminder','race_id',v_reminder.race_id,'race_name',v_reminder.name,'deadline',v_reminder.deadline),
        'automatic-lineup-reminder-'||v_reminder.id,null);
      v_reminders:=v_reminders+1;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Automatic lineup reminder failed: %',sqlerrm;
    END;
  END LOOP;
  for v_row in
    with accepted_entries as (
      select rte.id race_team_entry_id,rte.race_id,rte.club_id,rte.participating_club_id,rte.status entry_status,rte.missed_startlist_at,r.category race_category,r.status race_status,rte.entry_source,
             r.name race_name,r.start_date::date race_start_date,
             coalesce((select rs.stage_date::timestamp + make_interval(
               hours=>coalesce(rs.planned_start_hour_number,r.planned_start_hour_number,12),
               mins=>coalesce(rs.planned_start_minute,r.planned_start_minute,0))
               from public.race_stages rs where rs.race_id=r.id order by rs.stage_number limit 1),
               r.start_date::timestamp + make_interval(hours=>coalesce(r.planned_start_hour_number,12),mins=>coalesce(r.planned_start_minute,0))) as race_start_game_at,
             rer.rider_submission_deadline_game_at as rider_deadline_game_at,
             rp.id race_preparation_id,rp.status prep_status,rp.startlist_status,
             coalesce(rp.rider_submission_deadline_on,rer.rider_submission_deadline::date,
               case when rer.rider_submission_deadline_season_number is not null then make_date(1999+rer.rider_submission_deadline_season_number::int,rer.rider_submission_deadline_month_number::int,rer.rider_submission_deadline_day_number::int) end,
               r.start_date::date-3)::date as rider_deadline,
             coalesce(rer.min_riders_per_team,0) min_riders,coalesce(rer.max_riders_per_team,999) max_riders
      from public.race_team_entries rte
      join public.races r on r.id=rte.race_id
      left join public.race_preparations rp on rp.race_id=rte.race_id and (rp.club_id=rte.club_id or rp.participating_club_id=rte.participating_club_id or rp.participating_club_id=rte.club_id)
      left join public.race_entry_rules rer on rer.race_id=rte.race_id
      where rte.status in ('accepted','confirmed') and rte.missed_startlist_at is null
        and coalesce(rte.is_ai_filler,false) is false and coalesce(rte.entry_source,'user')<>'ai_fill'
    ), counts as (
      select ae.*,(select count(*) from public.race_preparation_riders rpr where rpr.race_preparation_id=ae.race_preparation_id)::integer saved_riders
      from accepted_entries ae
    )
    select * from counts
    where rider_deadline is not null
      and ((rider_deadline_game_at is not null and v_current_game_at>=rider_deadline_game_at)
        or (rider_deadline_game_at is null and v_current_game_date>=rider_deadline))
      and coalesce(prep_status,'draft') not in ('submitted','locked','sent_to_engine','missed_startlist')
      and coalesce(startlist_status,'draft') not in ('submitted','locked','sent_to_engine','missed_startlist')
  loop
    begin
      select exists(select 1 from public.clubs c where c.id=v_row.club_id and c.owner_user_id is not null and c.club_type='main' and c.is_active and c.deleted_at is null)
        and v_row.entry_status='accepted' and v_row.entry_source='user' and v_row.race_category in ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT') into v_regular;
      if v_regular then
        -- Never alter completed/cancelled or historical race entries.
        if v_row.race_status not in ('scheduled','active') or v_row.race_start_date<v_current_game_date then continue; end if;
        -- Recheck after the entry lock in case a manager submitted while the deadline batch was loading.
        perform 1 from public.race_team_entries where id=v_row.race_team_entry_id and status='accepted' and missed_startlist_at is null for update;
        if not found then continue; end if;
        perform 1 from public.race_preparations where race_id=v_row.race_id and club_id=v_row.club_id for update;
        if exists(select 1 from public.race_preparations where race_id=v_row.race_id and club_id=v_row.club_id and (status<>'draft' or startlist_status<>'draft' or finance_transaction_id is not null)) then continue; end if;
        if v_current_game_at < v_row.race_start_game_at then
          v_result:=private.complete_regular_race_lineup_v1(v_row.race_team_entry_id);
        else
          v_result:=jsonb_build_object('success',false,'mode','race_already_started');
        end if;
        select owner_user_id into v_owner_user_id from public.clubs where id=v_row.club_id;
        if v_result->>'mode' in ('insufficient_eligible_riders','race_already_started') then
          -- A missed selection does not use the deliberate-withdrawal penalty path.
          update public.race_team_entries set status='withdrawn',withdrawn_at=now(),missed_startlist_at=now(),
            decision_reason='Automatic lineup unavailable; withdrawn without penalty.',updated_at=now()
          where id=v_row.race_team_entry_id and status='accepted' and missed_startlist_at is null;
          update public.race_preparations set status='cancelled',startlist_status='missed_startlist',locked_at=now(),
            metadata=metadata||jsonb_build_object('automatic_lineup_withdrawn',true,'reason',v_result->>'mode'),updated_at=now()
          where race_id=v_row.race_id and club_id=v_row.club_id and status='draft' and finance_transaction_id is null;
          v_result:=v_result||jsonb_build_object('success',true,'mode','withdrawn_without_penalty');
          if v_owner_user_id is not null then
            perform public.create_user_game_notification_v1(v_owner_user_id,'RACE_PLAN_NEEDS_ATTENTION','Race lineup unavailable: '||v_row.race_name,
              'Your team could not be given a valid lineup before the race start. It was withdrawn without a missed-selection penalty.',
              '/dashboard/race-preparation?tab=acceptedRaces',jsonb_build_object('event_type','automatic_lineup_withdrawn','race_id',v_row.race_id,'race_name',v_row.race_name),
              'automatic-lineup-withdrawn-'||v_row.race_team_entry_id,null);
          end if;
        elsif v_result->>'mode'='automatic_lineup_submitted' and v_owner_user_id is not null then
          perform public.create_user_game_notification_v1(v_owner_user_id,'RACE_PLAN_FINALISED','Automatic race lineup: '||v_row.race_name,
            format('Your Race Plan was submitted with %s eligible riders (%s automatically selected). No missed-selection penalty was applied.',v_result->>'rider_count',v_result->>'added'),
            '/dashboard/race-preparation?tab=stagePlans&raceId='||v_row.race_id,jsonb_build_object('event_type','automatic_lineup_submitted','race_id',v_row.race_id,'race_name',v_row.race_name,'rider_count',v_result->'rider_count','added',v_result->'added'),
            'automatic-lineup-submitted-'||v_row.race_team_entry_id,null);
        end if;
      elsif v_current_game_at >= v_row.race_start_game_at then
        v_result := public.mark_race_preparation_missed_startlist_v1(v_row.race_id,v_row.club_id,'Race started without a valid submitted Race Plan.');
      elsif v_row.race_preparation_id is not null and v_row.saved_riders between v_row.min_riders and v_row.max_riders then
        begin
          v_submit_result := public.submit_race_preparation_v1(v_row.race_id,v_row.club_id,'auto-deadline-finalise-'||v_row.race_preparation_id::text);
          perform public.sync_submitted_race_preparation_to_participants_v1(v_row.race_preparation_id);
          select coalesce(nullif(to_jsonb(c)->>'owner_user_id','')::uuid,nullif(to_jsonb(c)->>'owner_auth_user_id','')::uuid)
            into v_owner_user_id from public.clubs c where c.id=v_row.club_id;
          if v_owner_user_id is not null then
            perform public.create_user_game_notification_v1(v_owner_user_id,'RACE_PLAN_FINALISED','Race Plan auto-submitted: '||v_row.race_name,
              'The rider deadline was reached, so the saved Race Plan was submitted automatically and Stage Plans are now available.',
              '/dashboard/race-preparation?tab=stagePlans&raceId='||v_row.race_id::text,
              jsonb_build_object('event_type','race_plan_auto_submitted','race_id',v_row.race_id,'club_id',v_row.club_id,'race_name',v_row.race_name,'race_preparation_id',v_row.race_preparation_id,'rider_deadline_game_at',v_row.rider_deadline_game_at,'result',v_submit_result),
              'race-plan-auto-submitted-'||v_row.club_id::text||'-'||v_row.race_id::text,null);
          end if;
          v_result := jsonb_build_object('success',true,'mode','auto_submitted_complete_draft','submit_result',v_submit_result);
        exception when others then
          v_result := jsonb_build_object('success',false,'mode','auto_submit_failed','error',sqlerrm,'race_preparation_id',v_row.race_preparation_id,'saved_riders',v_row.saved_riders,'min_riders',v_row.min_riders,'max_riders',v_row.max_riders);
        end;
      else
        v_result := public.mark_race_preparation_missed_startlist_v1(v_row.race_id,v_row.club_id,'Rider deadline passed with no valid submitted startlist.');
      end if;
      if coalesce((v_result->>'success')::boolean,false) then
        v_processed := v_processed || jsonb_build_array(jsonb_build_object('race_id',v_row.race_id,'race_name',v_row.race_name,'club_id',v_row.club_id,'race_team_entry_id',v_row.race_team_entry_id,'race_preparation_id',v_row.race_preparation_id,'saved_riders',v_row.saved_riders,'result',v_result));
      else
        v_failed := v_failed || jsonb_build_array(jsonb_build_object('race_id',v_row.race_id,'race_name',v_row.race_name,'club_id',v_row.club_id,'race_team_entry_id',v_row.race_team_entry_id,'race_preparation_id',v_row.race_preparation_id,'saved_riders',v_row.saved_riders,'result',v_result));
      end if;
    exception when others then
      v_failed := v_failed || jsonb_build_array(jsonb_build_object('race_id',v_row.race_id,'race_name',v_row.race_name,'club_id',v_row.club_id,'race_team_entry_id',v_row.race_team_entry_id,'race_preparation_id',v_row.race_preparation_id,'saved_riders',v_row.saved_riders,'error',sqlerrm));
    end;
  end loop;
  return jsonb_build_object('success',true,'version','automatic_minimum_lineup_v1','reminders_checked',v_reminders,'current_game_at',v_current_game_at,'processed',v_processed,'failed',v_failed);
end;
$function$;
-- These scheduler routines are backend-only; do not expose financial or lineup writes to browsers.
REVOKE EXECUTE ON FUNCTION public.process_due_race_startlist_deadlines_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_race_startlist_deadlines_v1() TO service_role;
REVOKE EXECUTE ON FUNCTION public.process_due_game_notifications_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.process_due_game_notifications_v1() TO service_role;
