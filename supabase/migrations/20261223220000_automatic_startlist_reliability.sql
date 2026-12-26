-- Production function snapshot, 2026-12-23. Review and runtime validation required.
BEGIN;
CREATE OR REPLACE FUNCTION private.complete_regular_race_lineup_v1(p_entry_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  e record; prep public.race_preparations%rowtype;
  eligible uuid[]; chosen uuid[]; retained int; added int; target_count int;
  result jsonb; old_squad text:=current_setting('app.race_prep_participating_club_id',true);
  old_role text:=current_setting('request.jwt.claim.role',true);
  v_leader uuid; v_asset_table text; v_asset record; v_replacement uuid; v_snapshot jsonb;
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
  IF private.registration_v2_enabled(e.race_id) THEN
    -- Enforce the same exact clock boundary even if the helper is invoked directly.
    IF NOT EXISTS (
      SELECT 1 FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
      WHERE rr.race_id=e.race_id AND r.status='scheduled'
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= rr.rider_submission_deadline_game_at
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < private.registration_v2_stage1_at(e.race_id)
    ) THEN RETURN jsonb_build_object('success',false,'mode','registration_v2_not_due_or_started'); END IF;
  END IF;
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
  FOREACH v_asset_table IN ARRAY ARRAY['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] LOOP
    EXECUTE format('UPDATE public.%I c SET status=''available'',current_assignment_type=NULL,current_assignment_id=NULL,current_assignment_label=NULL,assignment_locked=false,assignment_start_game_date=NULL,assignment_end_game_date=NULL,updated_at=now() WHERE c.club_id=$1 AND c.status=''assigned'' AND c.current_assignment_type=''race_preparation'' AND c.assignment_end_game_date<public.get_current_game_date_date() AND EXISTS(SELECT 1 FROM public.race_preparations p JOIN public.races r ON r.id=p.race_id WHERE p.id=c.current_assignment_id AND r.status=''completed'')',v_asset_table) USING e.club_id;
  END LOOP;

  DELETE FROM public.race_preparation_staff s WHERE s.race_preparation_id=prep.id AND (NOT EXISTS(SELECT 1 FROM public.club_staff cs WHERE cs.id=s.staff_id AND cs.club_id=e.club_id AND cs.is_active) OR EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) b WHERE b.resource_type='staff' AND b.resource_id=s.staff_id));

  INSERT INTO public.race_preparation_staff(race_preparation_id,staff_id,role_type,assignment_scope,staff_snapshot_json,effect_snapshot_json,metadata)
  SELECT prep.id,s.id,s.role_type,'race',to_jsonb(s),'{}'::jsonb,jsonb_build_object('automatic_lineup',true)
  FROM (SELECT DISTINCT ON (cs.role_type) cs.* FROM public.club_staff cs
    WHERE cs.club_id=e.club_id AND cs.is_active AND cs.team_scope='all'
      AND cs.role_type IN ('mechanic','team_doctor','physio')
      AND NOT EXISTS(SELECT 1 FROM public.race_preparation_staff x WHERE x.race_preparation_id=prep.id AND x.role_type=cs.role_type)
      AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) b WHERE b.resource_type='staff' AND b.resource_id=cs.id)
    ORDER BY cs.role_type,random()) s;
  FOR v_asset IN SELECT * FROM public.race_preparation_assets WHERE race_preparation_id=prep.id ORDER BY asset_slot_key,id LOOP
    v_asset_table:=CASE v_asset.asset_key WHEN 'team_car' THEN 'club_team_cars' WHEN 'team_bus' THEN 'club_team_buses' WHEN 'equipment_van' THEN 'club_equipment_vans' WHEN 'medical_van' THEN 'club_medical_vans' WHEN 'mobile_workshop' THEN 'club_mobile_workshops' ELSE NULL END;
    IF v_asset_table IS NULL THEN CONTINUE; END IF;
    EXECUTE format('SELECT c.id,to_jsonb(c) FROM public.%I c WHERE c.club_id=$1 AND c.condition_percent>=30 AND ((c.status=''available'' AND NOT coalesce(c.assignment_locked,false)) OR (c.status=''assigned'' AND c.current_assignment_type=''race_preparation'' AND c.current_assignment_id=$2)) AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1($1,$3,$2) b WHERE b.resource_type=''asset'' AND b.resource_id=c.id) AND NOT EXISTS(SELECT 1 FROM public.race_preparation_assets a WHERE a.race_preparation_id=$2 AND a.id<>$4 AND a.asset_id=c.id) ORDER BY (c.id=$5) DESC,random() LIMIT 1 FOR UPDATE OF c',v_asset_table) INTO v_replacement,v_snapshot USING e.club_id,prep.id,e.race_id,v_asset.id,v_asset.asset_id;
    IF v_replacement IS NULL THEN DELETE FROM public.race_preparation_assets WHERE id=v_asset.id;
    ELSIF v_replacement<>v_asset.asset_id THEN UPDATE public.race_preparation_assets SET asset_id=v_replacement,display_name=v_snapshot->>'display_name',asset_snapshot_json=v_snapshot,effect_snapshot_json='{}'::jsonb,updated_at=now() WHERE id=v_asset.id;
    END IF;
  END LOOP;

  FOR v_asset IN SELECT * FROM (VALUES ('team_car','team_car_1','club_team_cars'),('team_bus','team_bus','club_team_buses'),('equipment_van','equipment_van','club_equipment_vans'),('medical_van','medical_van','club_medical_vans'),('mobile_workshop','mobile_workshop','club_mobile_workshops')) AS x(asset_key,slot_key,table_name) LOOP
    IF EXISTS(SELECT 1 FROM public.race_preparation_assets a WHERE a.race_preparation_id=prep.id AND a.asset_key=v_asset.asset_key) THEN CONTINUE; END IF;
    EXECUTE format('SELECT c.id,to_jsonb(c) FROM public.%I c WHERE c.club_id=$1 AND c.condition_percent>=30 AND c.status=''available'' AND NOT coalesce(c.assignment_locked,false) AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1($1,$3,$2) b WHERE b.resource_type=''asset'' AND b.resource_id=c.id) ORDER BY random() LIMIT 1 FOR UPDATE OF c',v_asset.table_name) INTO v_replacement,v_snapshot USING e.club_id,prep.id,e.race_id;
    IF v_replacement IS NOT NULL THEN
      INSERT INTO public.race_preparation_assets(race_preparation_id,asset_key,asset_slot_key,asset_id,display_name,asset_snapshot_json,metadata) VALUES(prep.id,v_asset.asset_key,v_asset.slot_key,v_replacement,v_snapshot->>'display_name',v_snapshot,jsonb_build_object('automatic_lineup',true));
    END IF;
  END LOOP;

  PERFORM 1 FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND EXISTS(SELECT 1 FROM public.race_preparation_supplies s WHERE s.race_preparation_id=prep.id AND s.supply_key=c.supply_key) ORDER BY c.supply_key FOR UPDATE OF c;
  UPDATE public.race_preparation_supplies s SET quantity_reserved=least(s.quantity_reserved,greatest(0,coalesce((SELECT c.quantity_available FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND c.supply_key=s.supply_key),0))) WHERE s.race_preparation_id=prep.id AND s.quantity_reserved>greatest(0,coalesce((SELECT c.quantity_available FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND c.supply_key=s.supply_key),0));
  -- This helper is invoker-only and executable by the privileged scheduler only.
  -- Reuse the normal quote, finance, stage-plan creation and participant sync.
  PERFORM set_config('app.race_prep_participating_club_id',e.participating_club_id::text,true);
  PERFORM set_config('request.jwt.claim.role','service_role',true);
  BEGIN
    result:=public.submit_race_preparation_v1(e.race_id,e.club_id,'auto-deadline-finalise-'||prep.id::text);
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'Could not lock asset %' THEN
      DELETE FROM public.race_preparation_assets WHERE race_preparation_id=prep.id AND asset_id::text=split_part(SQLERRM,' ',5);
      IF NOT FOUND THEN RAISE; END IF;
    ELSIF SQLERRM LIKE 'Could not reserve supply %' THEN
      UPDATE public.race_preparation_supplies SET quantity_reserved=0 WHERE race_preparation_id=prep.id AND supply_key=split_part(split_part(SQLERRM,' ',5),'.',1);
      IF NOT FOUND THEN RAISE; END IF;
    ELSIF SQLERRM LIKE 'Race supply reservation exceeds available unreserved stock for %' THEN
      UPDATE public.race_stage_plans SET rider_supplies_json='{}'::jsonb WHERE race_preparation_id=prep.id AND status='draft' AND rider_supplies_json IS DISTINCT FROM '{}'::jsonb;
    ELSE RAISE;
    END IF;
    result:=public.submit_race_preparation_v1(e.race_id,e.club_id,'auto-deadline-finalise-'||prep.id::text);
  END;
  IF coalesce((result->>'success')::boolean,false) IS NOT TRUE THEN RAISE EXCEPTION 'Automatic submission unsuccessful'; END IF;
  PERFORM public.sync_submitted_race_preparation_to_participants_v1(prep.id);
  PERFORM set_config('request.jwt.claim.role',coalesce(old_role,''),true);
  PERFORM set_config('app.race_prep_participating_club_id',coalesce(old_squad,''),true);
  RETURN jsonb_build_object('success',true,'mode','automatic_lineup_submitted','added',added,'retained',retained,'rider_count',cardinality(chosen),'race_preparation_id',prep.id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.process_rider_submission_deadlines_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_current_game_at timestamp without time zone;
  v_today_ordinal integer;
  v_entry record;
  v_race_id uuid;
  v_fill_result jsonb;
  v_checked_entries integer := 0;
  v_missed_entries integer := 0;
  v_affected_race_ids uuid[] := '{}';
  v_ai_fill_checked_races integer := 0;
  v_ai_entries_added integer := 0;
  v_riders_added integer := 0;
  v_results jsonb := '[]'::jsonb;
  v_ai_fill_results jsonb := '[]'::jsonb;
begin
  select * into v_current from public.get_current_game_date_parts() limit 1;
  if not found then
    return jsonb_build_object('success',false,'error','current_game_date_not_found');
  end if;
  v_current_game_at := public.get_current_game_timestamp()::timestamp without time zone;
  v_today_ordinal := public.game_date_ordinal_v1(v_current.season_number,v_current.month_number,v_current.day_number);

  for v_entry in
    select
      r.id as race_id,
      r.name as race_name,
      rte.id as race_team_entry_id,
      rte.club_id,
      coalesce(rte.participating_club_id,rte.club_id) as participating_club_id,
      coalesce(rer.min_riders_per_team,4) as required_riders,
      count(rpr.id)::integer as assigned_riders,
      rer.rider_submission_deadline_game_at,
      public.game_date_display_v1(rer.rider_submission_deadline_season_number,rer.rider_submission_deadline_month_number,rer.rider_submission_deadline_day_number) as rider_submission_deadline_display
    from public.races r
    join public.race_entry_rules rer on rer.race_id=r.id
    join public.race_team_entries rte on rte.race_id=r.id
    left join public.race_participant_riders rpr
      on rpr.race_id=r.id
     and rpr.team_id=coalesce(rte.participating_club_id,rte.club_id)
    where rte.status='accepted' and not exists (select 1 from public.clubs c where c.id=rte.club_id and c.owner_user_id is not null and c.club_type='main' and c.is_active and c.deleted_at is null and rte.entry_source='user' and r.category in ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT'))
      and coalesce(rte.is_ai_filler,false) is false
      and coalesce(rte.entry_source,'user') <> 'ai_fill'
      and (
        (rer.rider_submission_deadline_game_at is not null and v_current_game_at >= rer.rider_submission_deadline_game_at)
        or
        (rer.rider_submission_deadline_game_at is null and public.game_date_ordinal_v1(
          rer.rider_submission_deadline_season_number,rer.rider_submission_deadline_month_number,rer.rider_submission_deadline_day_number
        ) < v_today_ordinal)
      )
      and (
        r.start_date::timestamp + make_interval(
          hours=>coalesce((select rs.planned_start_hour_number from public.race_stages rs where rs.race_id=r.id order by rs.stage_number limit 1),r.planned_start_hour_number,12),
          mins=>coalesce((select rs.planned_start_minute from public.race_stages rs where rs.race_id=r.id order by rs.stage_number limit 1),r.planned_start_minute,0)
        )
      ) > v_current_game_at
    group by r.id,r.name,rte.id,rte.club_id,rte.participating_club_id,rer.min_riders_per_team,
      rer.rider_submission_deadline_game_at,
      rer.rider_submission_deadline_season_number,rer.rider_submission_deadline_month_number,rer.rider_submission_deadline_day_number
    having count(rpr.id)::integer < coalesce(rer.min_riders_per_team,4)
    order by r.start_date,r.name
  loop
    v_checked_entries := v_checked_entries + 1;
    update public.race_team_entries
    set status='missed_startlist',missed_startlist_at=now(),
        decision_reason=concat('Missed rider submission deadline. Required ',v_entry.required_riders,' riders, assigned ',v_entry.assigned_riders,'.'),
        updated_at=now()
    where id=v_entry.race_team_entry_id and status='accepted';
    if found then
      v_missed_entries := v_missed_entries + 1;
      insert into public.race_rider_submission_deadline_events(
        race_id,race_team_entry_id,club_id,event_type,required_riders,assigned_riders,current_game_date_display,notes
      ) values(
        v_entry.race_id,v_entry.race_team_entry_id,v_entry.club_id,'missed_startlist',v_entry.required_riders,v_entry.assigned_riders,
        public.game_date_display_v1(v_current.season_number,v_current.month_number,v_current.day_number),
        concat('Rider submission deadline was ',coalesce(v_entry.rider_submission_deadline_game_at::text,v_entry.rider_submission_deadline_display),'. Effective participating club: ',v_entry.participating_club_id,'.')
      ) on conflict (race_team_entry_id,event_type) do nothing;
      if not v_entry.race_id = any(v_affected_race_ids) then
        v_affected_race_ids := array_append(v_affected_race_ids,v_entry.race_id);
      end if;
    end if;
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'race_id',v_entry.race_id,'race_name',v_entry.race_name,'race_team_entry_id',v_entry.race_team_entry_id,
      'club_id',v_entry.club_id,'participating_club_id',v_entry.participating_club_id,
      'required_riders',v_entry.required_riders,'assigned_riders',v_entry.assigned_riders,
      'rider_submission_deadline_game_at',v_entry.rider_submission_deadline_game_at,'status','missed_startlist'));
  end loop;

  for v_race_id in select distinct unnest(v_affected_race_ids)
  loop
    v_ai_fill_checked_races := v_ai_fill_checked_races + 1;
    select public.fill_race_ai_teams_v1(v_race_id) into v_fill_result;
    v_ai_entries_added := v_ai_entries_added + coalesce((v_fill_result->>'ai_entries_added')::integer,0);
    v_riders_added := v_riders_added + coalesce((v_fill_result#>>'{rider_assignment_result,riders_added}')::integer,0);
    v_ai_fill_results := v_ai_fill_results || jsonb_build_array(v_fill_result);
  end loop;

  return jsonb_build_object(
    'success',true,'version','exact_game_timestamp_v2','current_game_at',v_current_game_at,
    'checked_entries',v_checked_entries,'missed_entries',v_missed_entries,
    'affected_races',coalesce(array_length(v_affected_race_ids,1),0),'results',v_results,
    'ai_fill_checked_races',v_ai_fill_checked_races,'ai_entries_added',v_ai_entries_added,'ai_riders_added',v_riders_added,
    'ai_fill_results',v_ai_fill_results);
end;
$function$;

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
  v_current_game_at := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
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
        -- Refresh the canonical clock after acquiring row locks. A waiting worker
        -- must not submit an opted-in race using an earlier cached time.
        if private.registration_v2_enabled(v_row.race_id) then
          v_current_game_at := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
          if v_current_game_at is null then raise exception 'Current game timestamp unavailable'; end if;
        end if;
        if v_current_game_at < v_row.race_start_game_at then
          v_result:=private.complete_regular_race_lineup_v1(v_row.race_team_entry_id);
        else
          v_result:=jsonb_build_object('success',false,'mode','race_already_started');
        end if;
        select owner_user_id into v_owner_user_id from public.clubs where id=v_row.club_id;
        if v_result->>'mode'='insufficient_eligible_riders' and v_current_game_at < v_row.race_start_game_at - interval '15 minutes' then v_result:=v_result||jsonb_build_object('retry_pending',true); elsif v_result->>'mode'='insufficient_eligible_riders' then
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

CREATE OR REPLACE FUNCTION public.mark_race_preparation_missed_startlist_v1(p_race_id uuid, p_club_id uuid, p_reason text DEFAULT 'Rider deadline passed without a submitted Race Plan.'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_race record;
  v_club record;
  v_entry record;
  v_prep record;
  v_race_class_code text;
  v_score_before integer;
  v_score_after integer;
  v_score_delta integer := -10;
  v_cash_penalty bigint := 0;
  v_event_id uuid;
  v_existing_event_id uuid;
  v_finance_result jsonb := '{}'::jsonb;
  v_owner_user_id uuid;
  v_deadline date;
  v_action_url text;
  v_exact_deadline timestamp without time zone;
  v_current_game_at timestamp without time zone;
  v_event_key text;
  v_decision_reason text;
begin
  select
    r.id,
    r.name,
    r.start_date::date as start_date,
    coalesce(r.end_date::date, r.start_date::date) as end_date,
    to_jsonb(r) as race_json
  into v_race
  from public.races r
  where r.id = p_race_id;

  if v_race.id is null then
    raise exception 'Race not found: %', p_race_id;
  end if;
  v_exact_deadline := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);
  if v_exact_deadline is not null then
    v_current_game_at := public.get_current_game_timestamp()::timestamp without time zone;
    if v_current_game_at < v_exact_deadline then
      return jsonb_build_object('success', false, 'not_due', true, 'race_id', p_race_id, 'exact_deadline_game_at', v_exact_deadline, 'current_game_at', v_current_game_at);
    end if;
  end if;

  select
    c.*,
    to_jsonb(c) as club_json
  into v_club
  from public.clubs c
  where c.id = p_club_id;

  if v_club.id is null then
    raise exception 'Club not found: %', p_club_id;
  end if;

  IF v_club.owner_user_id IS NOT NULL AND v_club.club_type='main' AND v_club.is_active AND v_club.deleted_at IS NULL AND v_race.race_json->>'category' IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT') AND EXISTS(SELECT 1 FROM public.race_team_entries e WHERE e.race_id=p_race_id AND e.club_id=p_club_id AND e.entry_source='user' AND NOT e.is_ai_filler) THEN
    RETURN jsonb_build_object('success',false,'mode','automatic_lineup_required','race_id',p_race_id,'club_id',p_club_id);
  END IF;
  v_owner_user_id := coalesce(
    nullif(v_club.club_json->>'owner_user_id', '')::uuid,
    nullif(v_club.club_json->>'owner_auth_user_id', '')::uuid
  );

  select *
  into v_entry
  from public.race_team_entries rte
  where rte.race_id = p_race_id
    and rte.club_id = p_club_id
  limit 1;

  select *
  into v_prep
  from public.race_preparations rp
  where rp.race_id = p_race_id
    and rp.club_id = p_club_id
  limit 1;

  select
    coalesce(
      rer.race_class_code,
      v_race.race_json->>'class',
      v_race.race_json->>'race_class',
      v_race.race_json->>'category'
    ),
    coalesce(
      rer.rider_submission_deadline::date,
      case
        when rer.rider_submission_deadline_season_number is not null
         and rer.rider_submission_deadline_month_number is not null
         and rer.rider_submission_deadline_day_number is not null
        then make_date(
          1999 + rer.rider_submission_deadline_season_number::int,
          rer.rider_submission_deadline_month_number::int,
          rer.rider_submission_deadline_day_number::int
        )
        else null
      end,
      v_race.start_date - 3
    )::date
  into v_race_class_code, v_deadline
  from public.race_entry_rules rer
  where rer.race_id = p_race_id
  limit 1;

  v_race_class_code := coalesce(
    v_race_class_code,
    v_race.race_json->>'class',
    v_race.race_json->>'race_class',
    v_race.race_json->>'category'
  );

  v_deadline := coalesce(v_deadline, v_race.start_date - 3);

  select
    coalesce(pr.missed_startlist_score_delta, -10),
    coalesce(pr.missed_startlist_cash, 0)
  into v_score_delta, v_cash_penalty
  from public.race_application_penalty_rules pr
  where pr.race_class_code = v_race_class_code
  limit 1;

  v_score_delta := coalesce(v_score_delta, -10);
  v_cash_penalty := coalesce(v_cash_penalty, 0);

  insert into public.club_race_commitment_scores (
    club_id,
    score,
    missed_startlist_count
  )
  values (
    p_club_id,
    50,
    0
  )
  on conflict (club_id) do nothing;

  select score
  into v_score_before
  from public.club_race_commitment_scores
  where club_id = p_club_id
  for update;

  select e.id
  into v_existing_event_id
  from public.race_commitment_score_events e
  where e.club_id = p_club_id
    and e.race_id = p_race_id
    and e.event_type = 'missed_startlist'
  limit 1;

  if v_existing_event_id is not null then
    v_finance_result :=
      public.finance_record_missed_startlist_fine_v1(v_existing_event_id);

    return jsonb_build_object(
      'success', true,
      'already_processed', true,
      'race_id', p_race_id,
      'club_id', p_club_id,
      'commitment_score_event_id', v_existing_event_id,
      'finance_result', v_finance_result,
      'message', 'Missed startlist already processed.'
    );
  end if;

  v_score_after := greatest(0, least(100, v_score_before + v_score_delta));

  v_decision_reason :=
    'Missed rider startlist deadline. Commitment score '
    || case when v_score_delta >= 0 then '+' else '' end
    || v_score_delta::text
    || ' and cash penalty $'
    || v_cash_penalty::text
    || ' applied.';

  update public.club_race_commitment_scores
  set
    score = v_score_after,
    missed_startlist_count = missed_startlist_count + 1,
    updated_at = now()
  where club_id = p_club_id;

  insert into public.race_commitment_score_events (
    club_id,
    race_id,
    race_team_entry_id,
    event_type,
    score_before,
    score_delta,
    score_after,
    cash_penalty,
    reason
  )
  values (
    p_club_id,
    p_race_id,
    v_entry.id,
    'missed_startlist',
    v_score_before,
    v_score_delta,
    v_score_after,
    v_cash_penalty,
    p_reason
  )
  returning id into v_event_id;

  v_finance_result :=
    public.finance_record_missed_startlist_fine_v1(v_event_id);

  update public.race_team_entries
  set
    missed_startlist_at = coalesce(missed_startlist_at, now()),
    decision_reason = v_decision_reason,
    updated_at = now()
  where race_id = p_race_id
    and club_id = p_club_id;

  if v_prep.id is null then
    insert into public.race_preparations (
      race_id,
      club_id,
      race_team_entry_id,
      status,
      startlist_status,
      rider_submission_deadline_on,
      locked_at,
      metadata
    )
    values (
      p_race_id,
      p_club_id,
      v_entry.id,
      'missed_startlist',
      'missed_startlist',
      v_deadline,
      now(),
      jsonb_build_object(
        'missed_startlist', true,
        'display_status', 'missed_startlist',
        'reason', p_reason,
        'locked_reason', 'Rider deadline passed without a valid submitted Race Plan.',
        'processed_at', now(),
        'commitment_score_event_id', v_event_id,
        'finance_result', v_finance_result,
        'score_before', v_score_before,
        'score_delta', v_score_delta,
        'score_after', v_score_after,
        'cash_penalty', v_cash_penalty
      )
    )
    returning * into v_prep;
  else
    update public.race_preparations
    set
      status = 'missed_startlist',
      startlist_status = 'missed_startlist',
      submitted_at = null,
      locked_at = coalesce(locked_at, now()),
      metadata =
        coalesce(metadata, '{}'::jsonb)
        || jsonb_build_object(
          'missed_startlist', true,
          'display_status', 'missed_startlist',
          'reason', p_reason,
          'locked_reason', 'Rider deadline passed without a valid submitted Race Plan.',
          'processed_at', now(),
          'commitment_score_event_id', v_event_id,
          'finance_result', v_finance_result,
          'score_before', v_score_before,
          'score_delta', v_score_delta,
          'score_after', v_score_after,
          'cash_penalty', v_cash_penalty
        ),
      updated_at = now()
    where id = v_prep.id
    returning * into v_prep;
  end if;

  v_action_url :=
    '/dashboard/race-preparation?tab=acceptedRaces&raceId=' || p_race_id::text;

  v_event_key :=
    'missed-startlist-' || p_club_id::text || '-' || p_race_id::text;

  if v_owner_user_id is not null then
    perform public.create_user_game_notification_v1(
      v_owner_user_id,
      'RACE_PLAN_NEEDS_ATTENTION',
      'Startlist missed: ' || v_race.name,
      'The rider deadline passed without a submitted Race Plan. Commitment score '
        || case when v_score_delta >= 0 then '+' else '' end
        || v_score_delta::text
        || '. Cash fine: $'
        || v_cash_penalty::text
        || '.',
      v_action_url,
      jsonb_build_object(
        'event_type', 'missed_startlist',
        'race_id', p_race_id,
        'club_id', p_club_id,
        'race_name', v_race.name,
        'race_class_code', v_race_class_code,
        'rider_deadline', v_deadline,
        'score_before', v_score_before,
        'score_delta', v_score_delta,
        'score_after', v_score_after,
        'cash_penalty', v_cash_penalty,
        'commitment_score_event_id', v_event_id,
        'finance_result', v_finance_result
      ),
      v_event_key,
      null
    );
  end if;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'race_name', v_race.name,
    'race_class_code', v_race_class_code,
    'club_id', p_club_id,
    'race_preparation_id', coalesce(v_prep.id, null),
    'race_team_entry_id', coalesce(v_entry.id, null),
    'rider_deadline', v_deadline,
    'score_before', v_score_before,
    'score_delta', v_score_delta,
    'score_after', v_score_after,
    'cash_penalty', v_cash_penalty,
    'commitment_score_event_id', v_event_id,
    'finance_result', v_finance_result,
    'notification_sent', v_owner_user_id is not null
  );
end;
$function$;
COMMIT;
