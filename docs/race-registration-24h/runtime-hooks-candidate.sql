-- DRAFT ONLY: apply after runtime-policy-candidate.sql on an isolated database.
BEGIN;
DO $guard$
BEGIN
  IF md5(pg_get_functiondef('get_exact_rider_submission_deadline_game_at_v1(uuid)'::regprocedure)) IS DISTINCT FROM '88437555579560eda9f5d36af606745e' THEN RAISE EXCEPTION 'Registration v2 baseline changed: get_exact_rider_submission_deadline_game_at_v1'; END IF;
  IF md5(pg_get_functiondef('process_race_application_preselection_v1()'::regprocedure)) IS DISTINCT FROM '40314db0e04a164c995e0076863a7279' THEN RAISE EXCEPTION 'Registration v2 baseline changed: process_race_application_preselection_v1'; END IF;
  IF md5(pg_get_functiondef('reopen_race_preparation_for_edit_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM '0e45fece4f0f31434980b360e19283eb' THEN RAISE EXCEPTION 'Registration v2 baseline changed: reopen_race_preparation_for_edit_v1'; END IF;
  IF md5(pg_get_functiondef('save_race_preparation_draft_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure)) IS DISTINCT FROM 'cc1c85e05102ef7d768a1b048daea0ef' THEN RAISE EXCEPTION 'Registration v2 baseline changed: save_race_preparation_draft_v1'; END IF;
  IF md5(pg_get_functiondef('save_race_stage_plan_v1_legacy_before_tt_native(uuid,uuid,uuid,uuid,integer,jsonb,jsonb,jsonb,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '05d124adc0e94efdea9d8c0fc3822437' THEN RAISE EXCEPTION 'Registration v2 baseline changed: save_race_stage_plan_v1_legacy_before_tt_native'; END IF;
  IF md5(pg_get_functiondef('submit_race_application_v1(uuid,uuid)'::regprocedure)) IS DISTINCT FROM 'f16df2a4d1952999d667b251a4d0901f' THEN RAISE EXCEPTION 'Registration v2 baseline changed: submit_race_application_v1'; END IF;
  IF md5(pg_get_functiondef('submit_race_preparation_v1(uuid,uuid,text)'::regprocedure)) IS DISTINCT FROM '5fae562c1de3521e09ce013ecbc34647' THEN RAISE EXCEPTION 'Registration v2 baseline changed: submit_race_preparation_v1'; END IF;
  IF md5(pg_get_functiondef('public.quote_race_preparation_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid)'::regprocedure)) IS DISTINCT FROM '3f9342acf06db98c420c495c8a7a22a9' THEN RAISE EXCEPTION 'Registration v2 baseline changed: quote_race_preparation_v1'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION private.registration_v2_keep_rider_keys(p_value jsonb,p_preparation_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'public','private','pg_temp' AS $$
 SELECT coalesce(jsonb_object_agg(x.key,x.value),'{}'::jsonb)
 FROM jsonb_each(CASE WHEN jsonb_typeof(p_value)='object' THEN p_value ELSE '{}'::jsonb END) x
 WHERE EXISTS(SELECT 1 FROM public.race_preparation_riders pr WHERE pr.race_preparation_id=p_preparation_id AND pr.rider_id::text=x.key)
$$;
CREATE OR REPLACE FUNCTION private.registration_v2_stage_shells(p_preparation_id uuid,p_race_id uuid)
RETURNS void LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE v jsonb;
BEGIN
  SELECT metadata->'registration_v2' INTO v FROM public.race_entry_rules WHERE race_id=p_race_id;
  IF coalesce(v->>'version','')<>'2' THEN RETURN; END IF;
  INSERT INTO public.race_stage_plans(race_preparation_id,race_id,stage_id,stage_number,stage_date,status,opens_on_game_date,locks_on_game_date,stage_objective,team_strategy,risk_level,stage_profile_snapshot_json,metadata)
  SELECT p_preparation_id,rs.race_id,rs.id,rs.stage_number,rs.stage_date,'draft',public.get_current_game_date_date(),
    (v->>'rider_lock_game_at')::date,'balanced','balanced','normal',to_jsonb(rs),jsonb_build_object('registration_v2_draft',true)
  FROM public.race_stages rs WHERE rs.race_id=p_race_id
  ON CONFLICT(race_preparation_id,stage_number) DO NOTHING;
  UPDATE public.race_stage_plans sp SET
    rider_equipment_json=private.registration_v2_keep_rider_keys(sp.rider_equipment_json,p_preparation_id),
    rider_roles_json=private.registration_v2_keep_rider_keys(sp.rider_roles_json,p_preparation_id),
    rider_individual_tactics_json=private.registration_v2_keep_rider_keys(sp.rider_individual_tactics_json,p_preparation_id),
    rider_supplies_json=private.registration_v2_keep_rider_keys(sp.rider_supplies_json,p_preparation_id),
    team_tactic_json=CASE WHEN sp.team_tactic_json ? 'tt_engine_roles_by_rider'
      THEN jsonb_set(sp.team_tactic_json,'{tt_engine_roles_by_rider}',private.registration_v2_keep_rider_keys(sp.team_tactic_json->'tt_engine_roles_by_rider',p_preparation_id)) ELSE sp.team_tactic_json END,
    locks_on_game_date=(v->>'rider_lock_game_at')::date
  WHERE sp.race_preparation_id=p_preparation_id AND sp.status='draft';
  UPDATE public.race_stage_plans sp SET team_tactic_json=jsonb_set(sp.team_tactic_json,'{tt_individual_tactics_by_rider}',private.registration_v2_keep_rider_keys(sp.team_tactic_json->'tt_individual_tactics_by_rider',p_preparation_id))
  WHERE sp.race_preparation_id=p_preparation_id AND sp.status='draft' AND sp.team_tactic_json ? 'tt_individual_tactics_by_rider';
END $$;
REVOKE ALL ON FUNCTION private.registration_v2_keep_rider_keys(jsonb,uuid),private.registration_v2_stage_shells(uuid,uuid) FROM PUBLIC,anon,authenticated;

-- Guarded replacements of existing lifecycle functions; retain original permissions.
CREATE OR REPLACE FUNCTION public.get_exact_rider_submission_deadline_game_at_v1(p_race_id uuid)
 RETURNS timestamp without time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_race record;
  v_stage_start timestamp without time zone;
begin
  if private.registration_v2_enabled(p_race_id) then
    return (select (metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp from public.race_entry_rules where race_id=p_race_id);
  end if;
  select r.id, r.start_date,
         r.planned_start_hour_number,
         r.planned_start_minute
  into v_race
  from public.races r
  where r.id = p_race_id;

  if not found then return null; end if;

  if extract(month from v_race.start_date)::int <> 1
     or extract(day from v_race.start_date)::int > 15 then
    return null;
  end if;

  select rs.stage_date::timestamp
         + make_interval(
             hours => coalesce(rs.planned_start_hour_number, v_race.planned_start_hour_number, 12),
             mins  => coalesce(rs.planned_start_minute, v_race.planned_start_minute, 0)
           )
  into v_stage_start
  from public.race_stages rs
  where rs.race_id = p_race_id
  order by rs.stage_number asc
  limit 1;

  if v_stage_start is null then
    v_stage_start := v_race.start_date::timestamp
      + make_interval(
          hours => coalesce(v_race.planned_start_hour_number, 12),
          mins  => coalesce(v_race.planned_start_minute, 0)
        );
  end if;

  return v_stage_start - interval '3 hours';
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_race_application_preselection_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_today_ordinal integer;
  r record;
  v_target integer;
  v_human_count integer;
  v_provisional integer := 0;
  v_reserves integer := 0;
  v_declined integer := 0;
  v_processed integer := 0;
  v_results jsonb := '[]'::jsonb;
begin
  select * into v_current
  from public.get_current_game_date_parts()
  limit 1;

  if not found then
    return jsonb_build_object('success', false, 'error', 'current_game_date_not_found');
  end if;

  v_today_ordinal := public.game_date_ordinal_v1(
    v_current.season_number,
    v_current.month_number,
    v_current.day_number
  );

  perform private.registration_v2_review_due();
  for r in
    select
      race.id as race_id,
      race.name as race_name,
      race.start_date,
      rules.target_teams,
      rules.min_teams,
      rules.max_teams,
      rules.team_list_announcement_season_number,
      rules.team_list_announcement_month_number,
      rules.team_list_announcement_day_number
    from public.races race
    join public.race_entry_rules rules on rules.race_id = race.id
    where race.status = 'scheduled'
      and not private.registration_v2_enabled(race.id)
      and extract(year from race.start_date)::integer - 1999 = v_current.season_number
      and extract(month from race.start_date)::integer >= 2
      and public.game_date_ordinal_v1(
            extract(year from race.start_date)::integer - 1999,
            extract(month from race.start_date)::integer,
            extract(day from race.start_date)::integer
          ) - 30 <= v_today_ordinal
      and public.game_date_ordinal_v1(
            rules.team_list_announcement_season_number,
            rules.team_list_announcement_month_number,
            rules.team_list_announcement_day_number
          ) > v_today_ordinal
      and lower(coalesce(race.metadata ->> 'application_preselection_completed', 'false')) not in ('true','1','yes')
    order by race.start_date, race.name
  loop
    v_target := coalesce(r.target_teams, r.min_teams, r.max_teams, 16);

    update public.race_team_entries e
    set
      commitment_score_snapshot = coalesce(
        e.commitment_score_snapshot,
        public.get_or_create_club_race_commitment_score_v1(e.club_id)
      ),
      acceptance_score = coalesce(
        e.acceptance_score,
        coalesce(
          e.commitment_score_snapshot,
          public.get_or_create_club_race_commitment_score_v1(e.club_id),
          50
        ) + (random() * 10)
      ),
      updated_at = now()
    where e.race_id = r.race_id
      and coalesce(e.is_ai_filler, false) = false
      and lower(coalesce(e.entry_source::text, 'user')) not in ('ai','ai_fill','ai_filler')
      and e.status in ('applied','under_review','provisionally_accepted');

    select count(*)::integer into v_human_count
    from public.race_team_entries e
    where e.race_id = r.race_id
      and coalesce(e.is_ai_filler, false) = false
      and lower(coalesce(e.entry_source::text, 'user')) not in ('ai','ai_fill','ai_filler')
      and e.status in ('applied','under_review','provisionally_accepted');

    v_provisional := 0;
    v_reserves := 0;
    v_declined := 0;

    if v_human_count > v_target + 2 then
      with ranked as (
        select e.id,
               row_number() over (
                 order by coalesce(e.acceptance_score,0) desc,
                          e.created_at asc,
                          e.id
               ) as rn
        from public.race_team_entries e
        where e.race_id = r.race_id
          and coalesce(e.is_ai_filler, false) = false
          and lower(coalesce(e.entry_source::text, 'user')) not in ('ai','ai_fill','ai_filler')
          and e.status in ('applied','under_review','provisionally_accepted')
      ), changed as (
        update public.race_team_entries e
        set
          status = case
            when ranked.rn <= v_target then 'provisionally_accepted'
            when ranked.rn <= v_target + 2 then 'under_review'
            else 'declined'
          end,
          review_round = 1,
          reviewed_at = now(),
          final_decision_at = case when ranked.rn > v_target + 2 then now() else null end,
          decision_reason = case
            when ranked.rn <= v_target then
              'Provisionally selected in the 30-day preliminary race application review. Final confirmation occurs when applications close.'
            when ranked.rn <= v_target + 2 then
              'Reserve #' || (ranked.rn - v_target)::text || ' after the 30-day preliminary race application review.'
            else
              'Declined in the 30-day preliminary race application review because the team ranked outside the target field plus two reserves.'
          end,
          updated_at = now()
        from ranked
        where e.id = ranked.id
        returning e.status, e.decision_reason
      )
      select
        count(*) filter (where status='provisionally_accepted')::integer,
        count(*) filter (where status='under_review' and decision_reason like 'Reserve #%')::integer,
        count(*) filter (where status='declined')::integer
      into v_provisional, v_reserves, v_declined
      from changed;
    end if;

    update public.races
    set metadata = coalesce(metadata,'{}'::jsonb) || jsonb_build_object(
          'application_preselection_completed', true,
          'application_preselection_completed_at', now(),
          'application_preselection_game_date', public.game_date_display_v1(
            v_current.season_number, v_current.month_number, v_current.day_number
          ),
          'application_preselection_target_teams', v_target,
          'application_preselection_reserve_slots', 2,
          'application_preselection_human_applicants', v_human_count,
          'application_preselection_provisional', v_provisional,
          'application_preselection_reserves', v_reserves,
          'application_preselection_declined', v_declined
        ),
        updated_at = now()
    where id = r.race_id;

    v_processed := v_processed + 1;
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'race_id', r.race_id,
      'race_name', r.race_name,
      'target_teams', v_target,
      'human_applicants', v_human_count,
      'provisional', v_provisional,
      'reserves', v_reserves,
      'declined', v_declined
    ));
  end loop;

  return jsonb_build_object(
    'success', true,
    'processed_races', v_processed,
    'results', v_results
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.submit_race_application_v1(p_race_id uuid, p_club_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid := p_club_id;
  v_category text;
  v_club_tier text;
  v_geo integer;
  v_registration_result jsonb;
begin
  if v_club_id is null then
    select public.get_my_primary_club_id() into v_club_id;
  end if;

  if v_club_id is null then
    return jsonb_build_object('success',false,'error','club_not_found');
  end if;

  -- Authenticated callers may submit only for an owned live club.
  if auth.uid() is null then
    return jsonb_build_object('success',false,'error','auth_required');
  end if;
  if public.saturn_test_account_requires_guard_v1()
      and not public.saturn_test_account_can_mutate_v1(v_club_id) then
    return jsonb_build_object('success',false,'error','test_account_ineligible_or_expired');
  end if;
  if not exists(select 1 from public.clubs c where c.id=v_club_id
      and c.owner_user_id=auth.uid() and c.deleted_at is null and c.is_active is true
      and c.is_ai is false) then
    return jsonb_build_object('success',false,'error','club_access_denied');
  end if;

  if exists (select 1 from public.races where id=p_race_id)
     and not public.club_race_application_allowed_v1(p_race_id) then
    return jsonb_build_object('success',false,'error','club_applications_not_allowed','can_apply',false,'race_id',p_race_id,'message','Club applications are unavailable for national qualifications, national championships and national-team competitions.');
  end if;

  select r.category::text,c.club_tier::text,
         public.race_ai_geographic_priority_v1(r.country_code,c.country_code)
  into v_category,v_club_tier,v_geo
  from public.races r
  join public.clubs c on c.id=v_club_id
  where r.id=p_race_id;

  if v_category in ('1.UWT','2.UWT')
     and not (
       v_club_tier='worldteam'
       or (v_club_tier='proteam' and coalesce(v_geo,3)<=2)
     ) then
    return jsonb_build_object(
      'success',false,
      'error','uwt_team_tier_not_eligible',
      'race_id',p_race_id,
      'club_id',v_club_id,
      'club_tier',v_club_tier,
      'message','UWT races accept WorldTeams globally and ProTeams only from the host country or same region. Continental and Amateur teams are not eligible.'
    );
  end if;

  if private.registration_v2_enabled(p_race_id) then
    perform 1 from public.race_entry_rules where race_id=p_race_id for update;
    if exists(select 1 from public.race_team_entries where race_id=p_race_id and club_id=v_club_id and status='declined' and decision_reason like 'Registration v2 preliminary rejection:%') then
      return jsonb_build_object('success',false,'error','preliminary_rejection_final');
    end if;
    v_registration_result:=public.submit_race_application_pre_uwt_policy_v1(p_race_id,v_club_id);
    if coalesce((v_registration_result->>'success')::boolean,false) then
      perform private.registration_v2_review_one(p_race_id);
      -- Return the actual resulting state if the late application was declined.
      select v_registration_result || jsonb_build_object('status',e.status,'decision_reason',e.decision_reason)
      into v_registration_result
      from public.race_team_entries e where e.race_id=p_race_id and e.club_id=v_club_id;
    end if;
    return v_registration_result;
  end if;
  return public.submit_race_application_pre_uwt_policy_v1(p_race_id,v_club_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.save_race_preparation_draft_v1(p_race_id uuid, p_club_id uuid, p_rider_ids uuid[] DEFAULT '{}'::uuid[], p_staff_ids uuid[] DEFAULT '{}'::uuid[], p_asset_assignments jsonb DEFAULT '[]'::jsonb, p_supply_reservations jsonb DEFAULT '{}'::jsonb, p_default_equipment_setup_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_today date;
  v_now_game timestamp without time zone;
  v_exact_deadline timestamp without time zone;

  v_race_start date;
  v_race_end date;
  v_setup_opens_on date;
  v_deadline_on date;

  v_race_team_entry_id uuid;
  v_entry_status text;

  v_existing_preparation_id uuid;
  v_existing_status text;
  v_preparation_id uuid;

  v_rider_ids uuid[] := coalesce(p_rider_ids, '{}'::uuid[]);
  v_staff_ids uuid[] := coalesce(p_staff_ids, '{}'::uuid[]);
  v_asset_assignments jsonb := coalesce(p_asset_assignments, '[]'::jsonb);
  v_supply_reservations jsonb := coalesce(p_supply_reservations, '{}'::jsonb);
  v_quote_asset_assignments jsonb := '[]'::jsonb;

  v_rider_count integer := 0;
  v_staff_count integer := 0;
  v_asset_count integer := 0;

  v_invalid_count integer := 0;
  v_duplicate_count integer := 0;
  v_duplicate_staff_roles text;

  v_quote jsonb;
  v_cost_breakdown jsonb;
  v_validation_snapshot jsonb;

  v_has_team_car boolean := false;
  v_result jsonb;
begin
  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to access this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  v_today := coalesce(v_today, current_date);
  v_now_game := public.get_current_game_timestamp()::timestamp without time zone;

  select
    r.start_date,
    r.end_date,
    rte.id,
    rte.status,
    coalesce(
      rer.rider_submission_deadline,
      public.make_game_rule_date_v1(
        rer.rider_submission_deadline_season_number,
        rer.rider_submission_deadline_month_number,
        rer.rider_submission_deadline_day_number
      ),
      r.start_date - 3
    )
  into
    v_race_start,
    v_race_end,
    v_race_team_entry_id,
    v_entry_status,
    v_deadline_on
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  left join public.race_team_entries rte
    on rte.race_id = r.id
   and rte.club_id = p_club_id
  where r.id = p_race_id;

  if v_race_start is null then
    raise exception 'Race not found';
  end if;

  if v_race_team_entry_id is null or v_entry_status <> 'accepted' then
    raise exception 'Club does not have an accepted entry for this race';
  end if;

  if private.registration_v2_enabled(p_race_id) then
    perform 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted' for update;
    if not found then raise exception 'Accepted entry required'; end if;
    v_now_game:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    if v_now_game IS NULL OR public.get_exact_rider_submission_deadline_game_at_v1(p_race_id) IS NULL then
      raise exception 'Authoritative race clock or lock not available';
    end if;
    v_today:=v_now_game::date;
    v_setup_opens_on:=v_today;
  else
    v_setup_opens_on := v_race_start - 15;
  end if;

  if v_today < v_setup_opens_on then
    raise exception 'Race Plan is not open yet. Opens on %', v_setup_opens_on;
  end if;

  v_exact_deadline := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);
  if v_exact_deadline is not null then
    if v_now_game >= v_exact_deadline then
      raise exception 'Rider submission deadline has passed. Deadline was %', v_exact_deadline;
    end if;
  elsif v_today > v_deadline_on then
    raise exception 'Rider submission deadline has passed. Deadline was %', v_deadline_on;
  end if;

  select rp.id, rp.status
  into v_existing_preparation_id, v_existing_status
  from public.race_preparations rp
  where rp.race_id = p_race_id
    and rp.club_id = p_club_id;

  if v_existing_status in ('submitted', 'locked', 'auto_defaulted', 'sent_to_engine') then
    raise exception
      'Race Plan is already %. Draft save is not allowed.',
      v_existing_status;
  end if;

  if jsonb_typeof(v_asset_assignments) <> 'array' then
    raise exception 'asset_assignments must be a JSON array';
  end if;

  if jsonb_typeof(v_supply_reservations) <> 'object' then
    raise exception 'supply_reservations must be a JSON object';
  end if;

  v_rider_count := coalesce(array_length(v_rider_ids, 1), 0);
  v_staff_count := coalesce(array_length(v_staff_ids, 1), 0);

  select count(*)
  into v_asset_count
  from jsonb_array_elements(v_asset_assignments);

  select exists (
    select 1
    from jsonb_array_elements(v_asset_assignments) elem
    where elem->>'asset_key' = 'team_car'
  )
  into v_has_team_car;

  select count(*) - count(distinct rider_id)
  into v_duplicate_count
  from unnest(v_rider_ids) as x(rider_id);

  if coalesce(v_duplicate_count, 0) > 0 then
    raise exception 'Duplicate riders are not allowed in Race Plan draft';
  end if;

  select count(*)
  into v_invalid_count
  from unnest(v_rider_ids) as x(rider_id)
  left join public.club_riders cr
    on cr.rider_id = x.rider_id
   and cr.club_id = public.race_prep_effective_rider_club_id_v1(p_club_id)
  left join public.riders r
    on r.id = x.rider_id
  where r.id is null
     or cr.club_id is null;

  if coalesce(v_invalid_count, 0) > 0 then
    raise exception '% selected rider(s) do not belong to this club or do not exist', v_invalid_count;
  end if;

  select count(*) - count(distinct staff_id)
  into v_duplicate_count
  from unnest(v_staff_ids) as x(staff_id);

  if coalesce(v_duplicate_count, 0) > 0 then
    raise exception 'Duplicate staff members are not allowed in Race Plan draft';
  end if;

  select count(*)
  into v_invalid_count
  from unnest(v_staff_ids) as x(staff_id)
  left join public.club_staff cs
    on cs.id = x.staff_id
   and cs.club_id = p_club_id
  where cs.id is null
     or cs.is_active is distinct from true
     or cs.role_type not in ('sport_director', 'team_doctor', 'physio', 'mechanic');

  if coalesce(v_invalid_count, 0) > 0 then
    raise exception
      '% selected staff member(s) are invalid. Only Sport Director, Team Doctor, Physio, and Mechanic are allowed.',
      v_invalid_count;
  end if;

  select string_agg(role_type, ', ' order by role_type)
  into v_duplicate_staff_roles
  from (
    select cs.role_type
    from unnest(v_staff_ids) as x(staff_id)
    join public.club_staff cs
      on cs.id = x.staff_id
     and cs.club_id = p_club_id
    group by cs.role_type
    having count(*) > 1
  ) d;

  if v_duplicate_staff_roles is not null then
    raise exception 'Only one staff member per race staff role is allowed. Duplicate role(s): %', v_duplicate_staff_roles;
  end if;

  -- Race-level assets.
  -- Team cars are now race-level slots:
  -- team_car_1, team_car_2, team_car_3.
  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(v_asset_assignments) elem
  )
  select count(*)
  into v_invalid_count
  from selected_assets
  where asset_key not in ('team_bus', 'equipment_van', 'mobile_workshop', 'medical_van', 'team_car')
     or asset_slot_key not in (
       'team_bus',
       'equipment_van',
       'mobile_workshop',
       'medical_van',
       'team_car_1',
       'team_car_2',
       'team_car_3'
     )
     or (
       asset_key <> 'team_car'
       and asset_slot_key <> asset_key
     )
     or (
       asset_key = 'team_car'
       and asset_slot_key not in ('team_car_1', 'team_car_2', 'team_car_3')
     )
     or asset_id is null;

  if coalesce(v_invalid_count, 0) > 0 then
    raise exception 'Invalid race-level asset assignment. Allowed keys: team_bus, equipment_van, mobile_workshop, medical_van, team_car. Team cars must use team_car_1, team_car_2, or team_car_3 slots.';
  end if;

  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(v_asset_assignments) elem
  )
  select count(*)
  into v_invalid_count
  from selected_assets sa
  where public.race_prep_asset_is_available_for_window_v1(
    sa.asset_key,
    sa.asset_id,
    p_club_id,
    v_race_start,
    v_race_end
  ) = false;

  if coalesce(v_invalid_count, 0) > 0 then
    raise exception '% selected asset(s) are not available, locked, below 30%% condition, or do not belong to this club', v_invalid_count;
  end if;

  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(v_asset_assignments) elem
  )
  select count(*)
  into v_invalid_count
  from (
    select asset_slot_key::text as duplicate_value
    from selected_assets
    group by asset_slot_key
    having count(*) > 1

    union all

    select asset_id::text as duplicate_value
    from selected_assets
    where asset_id is not null
    group by asset_id
    having count(*) > 1
  ) duplicates;

  if coalesce(v_invalid_count, 0) > 0 then
    raise exception 'Only one asset per Race Plan slot is allowed, and the same physical asset cannot be selected twice.';
  end if;

  if exists (
    select 1
    from jsonb_each(v_supply_reservations) s(key, value)
    where key not in (
      'bidons_water_bottles',
      'energy_gels',
      'nutrition_packs',
      'race_jersey_complete',
      'rain_jackets'
    )
  ) then
    raise exception 'Invalid Race Supplies key. Only approved Race Supplies are allowed.';
  end if;

  if exists (
    select 1
    from jsonb_each(v_supply_reservations) s(key, value)
    where jsonb_typeof(value) <> 'number'
       or value::text !~ '^[0-9]+$'
  ) then
    raise exception 'Supply quantities must be non-negative whole numbers';
  end if;

  if p_default_equipment_setup_id is not null
     and not exists (
       select 1
       from public.club_equipment_setup_presets cesp
       where cesp.id = p_default_equipment_setup_id
         and cesp.club_id = p_club_id
     )
  then
    raise exception 'Default equipment setup does not belong to this club';
  end if;

  -- Try quote with full asset list first.
  -- If quote_race_preparation_v1 is still old and rejects team_car,
  -- save will still succeed by quoting non-team-car assets and adding a warning.
  begin
    v_quote := public.quote_race_preparation_with_bonus_v1(
      p_race_id,
      p_club_id,
      v_rider_ids,
      v_staff_ids,
      v_asset_assignments,
      v_supply_reservations,
      p_default_equipment_setup_id
    );
  exception
    when others then
      if v_has_team_car then
        select coalesce(jsonb_agg(elem), '[]'::jsonb)
        into v_quote_asset_assignments
        from jsonb_array_elements(v_asset_assignments) elem
        where elem->>'asset_key' <> 'team_car';

        v_quote := public.quote_race_preparation_with_bonus_v1(
          p_race_id,
          p_club_id,
          v_rider_ids,
          v_staff_ids,
          v_quote_asset_assignments,
          v_supply_reservations,
          p_default_equipment_setup_id
        );

        v_quote :=
          jsonb_set(
            v_quote,
            '{warnings}',
            coalesce(v_quote->'warnings', '[]'::jsonb)
            || jsonb_build_array(
              'Team cars were saved on the Race Plan, but quote_race_preparation_v1 still needs team_car cost support.'
            ),
            true
          );
      else
        raise;
      end if;
  end;

  IF private.registration_v2_enabled(p_race_id) AND NOT coalesce((v_quote->>'is_valid')::boolean,false) THEN
    RAISE EXCEPTION 'Invalid Race Plan revision; previous valid plan retained';
  END IF;

  v_cost_breakdown := coalesce(v_quote->'cost_breakdown', '{}'::jsonb);

  v_validation_snapshot := jsonb_build_object(
    'quote_is_valid', coalesce((v_quote->>'is_valid')::boolean, false),
    'quote', v_quote,
    'bonus_preview', coalesce(v_quote->'bonus_preview', '{}'::jsonb),
    'standardized_bonus', coalesce(v_quote->'standardized_bonus', '{}'::jsonb),
    'standardized_bonus_totals', coalesce(v_quote->'standardized_bonus_totals', '{}'::jsonb),
    'errors', coalesce(v_quote->'errors', '[]'::jsonb),
    'warnings', coalesce(v_quote->'warnings', '[]'::jsonb),
    'rider_validation', coalesce(v_quote->'rider_validation', '[]'::jsonb),
    'staff_validation', coalesce(v_quote->'staff_validation', '[]'::jsonb),
    'asset_validation', coalesce(v_quote->'asset_validation', '[]'::jsonb),
    'supply_validation', coalesce(v_quote->'supply_validation', '[]'::jsonb)
  );

  insert into public.race_preparations (
    race_id,
    club_id,
    race_team_entry_id,
    status,
    startlist_status,
    setup_window_opens_on,
    rider_submission_deadline_on,
    default_equipment_setup_id,
    rider_count,
    staff_count,

    participation_cost_cash,
    travel_cost_cash,
    staff_travel_cost_cash,
    asset_transport_cost_cash,
    supplies_cost_cash,
    operations_cost_cash,
    total_cost_cash,

    cost_breakdown_json,
    team_policies_snapshot_json,
    validation_snapshot_json,
    metadata
  )
  values (
    p_race_id,
    p_club_id,
    v_race_team_entry_id,
    'draft',
    'draft',
    v_setup_opens_on,
    v_deadline_on,
    p_default_equipment_setup_id,
    v_rider_count,
    v_staff_count,

    coalesce((v_cost_breakdown->>'participation_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'rider_travel_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'staff_travel_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'asset_transport_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'supplies_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'operations_cost_cash')::bigint, 0),
    coalesce((v_cost_breakdown->>'total_cost_cash')::bigint, 0),

    v_cost_breakdown,
    coalesce(v_quote->'team_policies_snapshot', '{}'::jsonb),
    v_validation_snapshot,
    jsonb_build_object(
      'saved_as', 'draft',
      'saved_from_rpc', 'save_race_preparation_draft_v1',
      'saved_on_game_date', v_today
    )
  )
  on conflict (race_id, club_id)
  do update set
    race_team_entry_id = excluded.race_team_entry_id,
    status = 'draft',
    startlist_status = 'draft',
    submitted_at = null,
    locked_at = null,
    finance_transaction_id = null,
    setup_window_opens_on = excluded.setup_window_opens_on,
    rider_submission_deadline_on = excluded.rider_submission_deadline_on,
    default_equipment_setup_id = excluded.default_equipment_setup_id,
    rider_count = excluded.rider_count,
    staff_count = excluded.staff_count,

    participation_cost_cash = excluded.participation_cost_cash,
    travel_cost_cash = excluded.travel_cost_cash,
    staff_travel_cost_cash = excluded.staff_travel_cost_cash,
    asset_transport_cost_cash = excluded.asset_transport_cost_cash,
    supplies_cost_cash = excluded.supplies_cost_cash,
    operations_cost_cash = excluded.operations_cost_cash,
    total_cost_cash = excluded.total_cost_cash,

    cost_breakdown_json = excluded.cost_breakdown_json,
    team_policies_snapshot_json = excluded.team_policies_snapshot_json,
    validation_snapshot_json = excluded.validation_snapshot_json,
    metadata = race_preparations.metadata || excluded.metadata,
    updated_at = now()
  returning id
  into v_preparation_id;

  delete from public.race_preparation_riders
  where race_preparation_id = v_preparation_id;

  delete from public.race_preparation_staff
  where race_preparation_id = v_preparation_id;

  delete from public.race_preparation_assets
  where race_preparation_id = v_preparation_id;

  delete from public.race_preparation_supplies
  where race_preparation_id = v_preparation_id;

  insert into public.race_preparation_riders (
    race_preparation_id,
    rider_id,
    start_number,
    race_role,
    default_equipment_setup_id,
    availability_snapshot_json,
    rider_snapshot_json,
    metadata
  )
  select
    v_preparation_id,
    x.rider_id,
    x.ord::integer,
    'selected',
    p_default_equipment_setup_id,
    jsonb_build_object(
      'availability_status', r.availability_status,
      'fatigue', r.fatigue,
      'unavailable_until', r.unavailable_until,
      'unavailable_reason', r.unavailable_reason
    ),
    to_jsonb(r),
    jsonb_build_object('draft_order', x.ord)
  from unnest(v_rider_ids) with ordinality as x(rider_id, ord)
  join public.riders r
    on r.id = x.rider_id
  join public.club_riders cr
    on cr.rider_id = x.rider_id
   and cr.club_id = public.race_prep_effective_rider_club_id_v1(p_club_id)
  order by x.ord;

  insert into public.race_preparation_staff (
    race_preparation_id,
    staff_id,
    role_type,
    staff_snapshot_json,
    effect_snapshot_json,
    metadata
  )
  select
    v_preparation_id,
    cs.id,
    cs.role_type,
    to_jsonb(cs),
    jsonb_build_object(
      'expertise', cs.expertise,
      'experience', cs.experience,
      'leadership', cs.leadership,
      'efficiency', cs.efficiency,
      'role_type', cs.role_type
    ),
    jsonb_build_object('draft_assignment', true)
  from unnest(v_staff_ids) as x(staff_id)
  join public.club_staff cs
    on cs.id = x.staff_id
   and cs.club_id = p_club_id
  order by cs.role_type, cs.staff_name;

  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(v_asset_assignments) elem
  ),
  resolved_assets as (
    select
      sa.asset_key,
      sa.asset_slot_key,
      a.id as asset_id,
      a.display_name,
      to_jsonb(a) as asset_snapshot_json
    from selected_assets sa
    join public.club_team_buses a
      on a.id = sa.asset_id
     and a.club_id = p_club_id
    where sa.asset_key = 'team_bus'

    union all

    select
      sa.asset_key,
      sa.asset_slot_key,
      a.id as asset_id,
      a.display_name,
      to_jsonb(a) as asset_snapshot_json
    from selected_assets sa
    join public.club_equipment_vans a
      on a.id = sa.asset_id
     and a.club_id = p_club_id
    where sa.asset_key = 'equipment_van'

    union all

    select
      sa.asset_key,
      sa.asset_slot_key,
      a.id as asset_id,
      a.display_name,
      to_jsonb(a) as asset_snapshot_json
    from selected_assets sa
    join public.club_mobile_workshops a
      on a.id = sa.asset_id
     and a.club_id = p_club_id
    where sa.asset_key = 'mobile_workshop'

    union all

    select
      sa.asset_key,
      sa.asset_slot_key,
      a.id as asset_id,
      a.display_name,
      to_jsonb(a) as asset_snapshot_json
    from selected_assets sa
    join public.club_medical_vans a
      on a.id = sa.asset_id
     and a.club_id = p_club_id
    where sa.asset_key = 'medical_van'

    union all

    select
      sa.asset_key,
      sa.asset_slot_key,
      a.id as asset_id,
      a.display_name,
      to_jsonb(a) as asset_snapshot_json
    from selected_assets sa
    join public.club_team_cars a
      on a.id = sa.asset_id
     and a.club_id = p_club_id
    where sa.asset_key = 'team_car'
  )
  insert into public.race_preparation_assets (
    race_preparation_id,
    asset_key,
    asset_slot_key,
    asset_id,
    display_name,
    asset_snapshot_json,
    effect_snapshot_json,
    metadata
  )
  select
    v_preparation_id,
    asset_key,
    asset_slot_key,
    asset_id,
    display_name,
    asset_snapshot_json,
    jsonb_build_object(
      'support_value', asset_snapshot_json->>'support_value',
      'condition_percent', asset_snapshot_json->>'condition_percent'
    ),
    jsonb_build_object('draft_assignment', true)
  from resolved_assets
  order by asset_slot_key, asset_key;

  with requested_supplies as (
    select
      s.key as supply_key,
      (s.value::text)::integer as quantity_reserved
    from jsonb_each(v_supply_reservations) s(key, value)
    where (s.value::text)::integer > 0
  )
  insert into public.race_preparation_supplies (
    race_preparation_id,
    supply_key,
    quantity_reserved,
    quantity_consumed,
    supply_snapshot_json,
    bonus_snapshot_json,
    metadata
  )
  select
    v_preparation_id,
    rs.supply_key,
    rs.quantity_reserved,
    0,
    coalesce(to_jsonb(crs), '{}'::jsonb),
    jsonb_build_object('draft_reservation', true),
    jsonb_build_object('source', 'save_race_preparation_draft_v1')
  from requested_supplies rs
  left join public.club_race_supplies crs
    on crs.club_id = p_club_id
   and crs.supply_key = rs.supply_key
  order by rs.supply_key;

  v_result := jsonb_build_object(
    'success', true,
    'race_preparation_id', v_preparation_id,
    'status', 'draft',
    'startlist_status', 'draft',
    'race_id', p_race_id,
    'club_id', p_club_id,
    'race_team_entry_id', v_race_team_entry_id,
    'current_game_date', v_today,
    'setup_window_opens_on', v_setup_opens_on,
    'rider_submission_deadline_on', v_deadline_on,
    'rider_count', v_rider_count,
    'staff_count', v_staff_count,
    'asset_count', v_asset_count,
    'cost_breakdown', v_cost_breakdown,
    'bonus_preview', coalesce(v_quote->'bonus_preview', '{}'::jsonb),
    'standardized_bonus', coalesce(v_quote->'standardized_bonus', '{}'::jsonb),
    'standardized_bonus_totals', coalesce(v_quote->'standardized_bonus_totals', '{}'::jsonb),
    'validation_snapshot', v_validation_snapshot,
    'quote', v_quote
  );

  if private.registration_v2_enabled(p_race_id) then
    perform private.registration_v2_stage_shells(v_preparation_id,p_race_id);
  end if;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.submit_race_preparation_v1(p_race_id uuid, p_club_id uuid, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_today date;
  v_now_game timestamp without time zone;
  v_exact_deadline timestamp without time zone;

  v_rp public.race_preparations%rowtype;

  v_race_name text;
  v_race_start date;
  v_race_end date;
  v_deadline_on date;

  v_rider_ids uuid[] := '{}'::uuid[];
  v_staff_ids uuid[] := '{}'::uuid[];
  v_asset_assignments jsonb := '[]'::jsonb;
  v_supply_reservations jsonb := '{}'::jsonb;

  v_quote jsonb;
  v_quote_valid boolean := false;
  v_errors jsonb := '[]'::jsonb;
  v_cost_breakdown jsonb := '{}'::jsonb;

  v_total_cost bigint := 0;
  v_finance_transaction_id uuid;
  v_effective_idempotency_key text;

  v_asset record;
  v_supply record;
  v_update_count integer;

  v_stage_count integer := 0;
begin
  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to access this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  v_today := coalesce(v_today, current_date);
  v_now_game := public.get_current_game_timestamp()::timestamp without time zone;

  -- ------------------------------------------------------------
  -- Load and lock draft preparation row
  -- ------------------------------------------------------------

  select *
  into v_rp
  from public.race_preparations rp
  where rp.race_id = p_race_id
    and rp.club_id = p_club_id
  for update;

  if not found then
    raise exception 'No Race Preparation draft found for this race and club';
  end if;

  if v_rp.status <> 'draft' then
    raise exception 'Race Preparation cannot be submitted because status is %', v_rp.status;
  end if;

  if private.registration_v2_enabled(p_race_id) then
    if coalesce(v_rp.startlist_status,'') <> 'draft' or not exists (
      select 1 from public.race_team_entries e join public.races r on r.id=e.race_id
      where e.race_id=p_race_id and e.club_id=p_club_id and e.status='accepted'
        and e.missed_startlist_at is null and r.status='scheduled'
    ) then raise exception 'Race Plan no longer has an accepted scheduled race entry'; end if;
  end if;

  if v_rp.finance_transaction_id is not null then
    raise exception 'Race Preparation already has a finance transaction and cannot be submitted again';
  end if;

  -- ------------------------------------------------------------
  -- Race/deadline validation
  -- ------------------------------------------------------------

  select
    r.name,
    r.start_date,
    r.end_date,
    coalesce(
      rer.rider_submission_deadline,
      public.make_game_rule_date_v1(
        rer.rider_submission_deadline_season_number,
        rer.rider_submission_deadline_month_number,
        rer.rider_submission_deadline_day_number
      ),
      r.start_date - 3
    )
  into
    v_race_name,
    v_race_start,
    v_race_end,
    v_deadline_on
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  where r.id = p_race_id;

  if v_race_start is null then
    raise exception 'Race not found';
  end if;

  /*
   * The rider-deadline day is inclusive. Auto-submission may run on that
   * date, so only a later game date is rejected.
   */
  v_exact_deadline := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);
  if private.registration_v2_enabled(p_race_id) then
    v_now_game := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    if v_exact_deadline is null or v_now_game IS NULL or private.registration_v2_stage1_at(p_race_id) IS NULL
      or v_now_game < v_exact_deadline or v_now_game >= private.registration_v2_stage1_at(p_race_id)
      or coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
      or auth.uid() is not null
      or coalesce(p_idempotency_key,'') <> 'auto-deadline-finalise-'||v_rp.id::text
    then raise exception 'Race Plan is editable until its lock; only the automatic scheduler can finalize it.'; end if;
  end if;
  if v_exact_deadline is not null then
    if v_now_game >= v_exact_deadline and coalesce(p_idempotency_key, '') not like 'auto-deadline-finalise-%' then
      raise exception 'Rider submission deadline has passed. Deadline was %', v_exact_deadline;
    end if;
  elsif v_today > v_deadline_on then
    raise exception 'Rider submission deadline has passed. Deadline was %', v_deadline_on;
  end if;

  -- ------------------------------------------------------------
  -- Reconstruct draft payload
  -- ------------------------------------------------------------

  select coalesce(array_agg(rider_id order by start_number), '{}'::uuid[])
  into v_rider_ids
  from public.race_preparation_riders
  where race_preparation_id = v_rp.id;

  select coalesce(array_agg(staff_id order by role_type), '{}'::uuid[])
  into v_staff_ids
  from public.race_preparation_staff
  where race_preparation_id = v_rp.id;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'asset_key', asset_key,
        'asset_slot_key', coalesce(nullif(asset_slot_key, ''), asset_key),
        'asset_id', asset_id
      )
      order by coalesce(nullif(asset_slot_key, ''), asset_key), asset_key
    ),
    '[]'::jsonb
  )
  into v_asset_assignments
  from public.race_preparation_assets
  where race_preparation_id = v_rp.id;

  select coalesce(
    jsonb_object_agg(supply_key, quantity_reserved),
    '{}'::jsonb
  )
  into v_supply_reservations
  from public.race_preparation_supplies
  where race_preparation_id = v_rp.id
    and quantity_reserved > 0;

  -- ------------------------------------------------------------
  -- Re-run quote validation at submit time
  -- ------------------------------------------------------------

  v_quote := public.quote_race_preparation_with_bonus_v1(
    p_race_id,
    p_club_id,
    v_rider_ids,
    v_staff_ids,
    v_asset_assignments,
    v_supply_reservations,
    v_rp.default_equipment_setup_id
  );

  v_quote_valid := coalesce((v_quote->>'is_valid')::boolean, false);
  v_errors := coalesce(v_quote->'errors', '[]'::jsonb);

  if v_quote_valid is not true then
    raise exception 'Race Preparation quote is not valid: %', v_errors::text;
  end if;

  v_cost_breakdown := coalesce(v_quote->'cost_breakdown', '{}'::jsonb);
  v_total_cost := coalesce((v_cost_breakdown->>'total_cost_cash')::bigint, 0);

  -- ------------------------------------------------------------
  -- Lock selected race-level assets
  -- ------------------------------------------------------------

  for v_asset in
    select
      rpa.asset_key,
      rpa.asset_id
    from public.race_preparation_assets rpa
    where rpa.race_preparation_id = v_rp.id
    order by rpa.asset_key
  loop
    v_update_count := 0;

    if v_asset.asset_key = 'team_bus' then
      update public.club_team_buses
      set
        status = 'assigned',
        current_assignment_type = 'race_preparation',
        current_assignment_id = v_rp.id,
        current_assignment_label = v_race_name,
        assignment_locked = true,
        assignment_start_game_date = v_race_start,
        assignment_end_game_date = v_race_end,
        updated_at = now()
      where id = v_asset.asset_id
        and club_id = p_club_id
        and condition_percent >= 30
        and (
          (
            status = 'available'
            and coalesce(assignment_locked, false) = false
          )
          or (
            status = 'assigned'
            and coalesce(current_assignment_type, '') = 'race_preparation'
            -- Do not overwrite another preparation's reserved vehicle.
            and (not private.registration_v2_enabled(p_race_id) or current_assignment_id=v_rp.id)
          )
        );

      get diagnostics v_update_count = row_count;

    elsif v_asset.asset_key = 'equipment_van' then
      update public.club_equipment_vans
      set
        status = 'assigned',
        current_assignment_type = 'race_preparation',
        current_assignment_id = v_rp.id,
        current_assignment_label = v_race_name,
        assignment_locked = true,
        assignment_start_game_date = v_race_start,
        assignment_end_game_date = v_race_end,
        updated_at = now()
      where id = v_asset.asset_id
        and club_id = p_club_id
        and condition_percent >= 30
        and (
          (
            status = 'available'
            and coalesce(assignment_locked, false) = false
          )
          or (
            status = 'assigned'
            and coalesce(current_assignment_type, '') = 'race_preparation'
            -- Do not overwrite another preparation's reserved vehicle.
            and (not private.registration_v2_enabled(p_race_id) or current_assignment_id=v_rp.id)
          )
        );

      get diagnostics v_update_count = row_count;

    elsif v_asset.asset_key = 'mobile_workshop' then
      update public.club_mobile_workshops
      set
        status = 'assigned',
        current_assignment_type = 'race_preparation',
        current_assignment_id = v_rp.id,
        current_assignment_label = v_race_name,
        assignment_locked = true,
        assignment_start_game_date = v_race_start,
        assignment_end_game_date = v_race_end,
        updated_at = now()
      where id = v_asset.asset_id
        and club_id = p_club_id
        and condition_percent >= 30
        and (
          (
            status = 'available'
            and coalesce(assignment_locked, false) = false
          )
          or (
            status = 'assigned'
            and coalesce(current_assignment_type, '') = 'race_preparation'
            -- Do not overwrite another preparation's reserved vehicle.
            and (not private.registration_v2_enabled(p_race_id) or current_assignment_id=v_rp.id)
          )
        );

      get diagnostics v_update_count = row_count;

    elsif v_asset.asset_key = 'medical_van' then
      update public.club_medical_vans
      set
        status = 'assigned',
        current_assignment_type = 'race_preparation',
        current_assignment_id = v_rp.id,
        current_assignment_label = v_race_name,
        assignment_locked = true,
        assignment_start_game_date = v_race_start,
        assignment_end_game_date = v_race_end,
        updated_at = now()
      where id = v_asset.asset_id
        and club_id = p_club_id
        and condition_percent >= 30
        and (
          (
            status = 'available'
            and coalesce(assignment_locked, false) = false
          )
          or (
            status = 'assigned'
            and coalesce(current_assignment_type, '') = 'race_preparation'
            -- Do not overwrite another preparation's reserved vehicle.
            and (not private.registration_v2_enabled(p_race_id) or current_assignment_id=v_rp.id)
          )
        );

      get diagnostics v_update_count = row_count;

    elsif v_asset.asset_key = 'team_car' then
      update public.club_team_cars
      set
        status = 'assigned',
        current_assignment_type = 'race_preparation',
        current_assignment_id = v_rp.id,
        current_assignment_label = v_race_name,
        assignment_locked = true,
        assignment_start_game_date = v_race_start,
        assignment_end_game_date = v_race_end,
        updated_at = now()
      where id = v_asset.asset_id
        and club_id = p_club_id
        and condition_percent >= 30
        and (
          (
            status = 'available'
            and coalesce(assignment_locked, false) = false
          )
          or (
            status = 'assigned'
            and coalesce(current_assignment_type, '') = 'race_preparation'
            -- Do not overwrite another preparation's reserved vehicle.
            and (not private.registration_v2_enabled(p_race_id) or current_assignment_id=v_rp.id)
          )
        );

      get diagnostics v_update_count = row_count;

    else
      raise exception 'Invalid race-level asset key: %', v_asset.asset_key;
    end if;

    if v_update_count <> 1 then
      raise exception
        'Could not lock asset %. It may no longer be available, may be assigned, locked, or below 30%% condition.',
        v_asset.asset_key;
    end if;
  end loop;

  -- ------------------------------------------------------------
  -- Deduct reserved Race Supplies from available inventory
  -- This is reservation by removal from available stock.
  -- Stage consumption later uses race_preparation_supplies.
  -- ------------------------------------------------------------

  for v_supply in
    select
      rps.supply_key,
      rps.quantity_reserved
    from public.race_preparation_supplies rps
    where rps.race_preparation_id = v_rp.id
      and rps.quantity_reserved > 0
    order by rps.supply_key
  loop
    update public.club_race_supplies crs
    set
      quantity_available = crs.quantity_available - v_supply.quantity_reserved,
      metadata = coalesce(crs.metadata, '{}'::jsonb) || jsonb_build_object(
        'last_race_reservation', jsonb_build_object(
          'race_preparation_id', v_rp.id,
          'race_id', p_race_id,
          'race_name', v_race_name,
          'quantity_reserved', v_supply.quantity_reserved,
          'reserved_on_game_date', v_today
        )
      ),
      updated_at = now()
    where crs.club_id = p_club_id
      and crs.supply_key = v_supply.supply_key
      and crs.quantity_available >= v_supply.quantity_reserved;

    get diagnostics v_update_count = row_count;

    if v_update_count <> 1 then
      raise exception
        'Could not reserve supply %. Quantity may no longer be available.',
        v_supply.supply_key;
    end if;
  end loop;

  -- ------------------------------------------------------------
  -- Charge finance
  -- Uses real ledger function.
  -- ------------------------------------------------------------

  v_effective_idempotency_key := coalesce(
    nullif(p_idempotency_key, ''),
    'race_preparation_submit:' || v_rp.id::text
  );

  if v_total_cost > 0 then
    perform set_config('finance.internal', '1', true);

    select public.finance_spend_from_club(
      p_club_id,
      v_total_cost,
      'race_preparation_cost',
      'SINK',
      v_effective_idempotency_key,
      jsonb_build_object(
        'kind', 'race_preparation_submit',
        'race_preparation_id', v_rp.id,
        'race_id', p_race_id,
        'race_name', v_race_name,
        'club_id', p_club_id,
        'cost_breakdown', v_cost_breakdown,
        'team_policies_snapshot', coalesce(v_quote->'team_policies_snapshot', '{}'::jsonb),
        'submitted_on_game_date', v_today
      )
    )
    into v_finance_transaction_id;
    if private.registration_v2_enabled(p_race_id) and v_finance_transaction_id is null then
      raise exception 'Race Plan expense did not return a finance transaction';
    end if;
  else
    v_finance_transaction_id := null;
  end if;

  -- ------------------------------------------------------------
  -- Mark Race Plan submitted
  -- ------------------------------------------------------------

  update public.race_preparations rp
  set
    status = 'submitted',
    startlist_status = 'submitted',
    submitted_at = now(),

    setup_window_opens_on = case when private.registration_v2_enabled(p_race_id) then v_rp.setup_window_opens_on else v_race_start - 15 end,
    rider_submission_deadline_on = v_deadline_on,

    participation_cost_cash = coalesce((v_cost_breakdown->>'participation_cost_cash')::bigint, 0),
    travel_cost_cash = coalesce((v_cost_breakdown->>'rider_travel_cost_cash')::bigint, 0),
    staff_travel_cost_cash = coalesce((v_cost_breakdown->>'staff_travel_cost_cash')::bigint, 0),
    asset_transport_cost_cash = coalesce((v_cost_breakdown->>'asset_transport_cost_cash')::bigint, 0),
    supplies_cost_cash = coalesce((v_cost_breakdown->>'supplies_cost_cash')::bigint, 0),
    operations_cost_cash = coalesce((v_cost_breakdown->>'operations_cost_cash')::bigint, 0),
    total_cost_cash = v_total_cost,

    finance_transaction_id = v_finance_transaction_id,

    cost_breakdown_json = v_cost_breakdown,
    team_policies_snapshot_json = coalesce(v_quote->'team_policies_snapshot', '{}'::jsonb),
    validation_snapshot_json = jsonb_build_object(
      'quote_is_valid', true,
      'submitted_quote', v_quote,
      'bonus_preview', coalesce(v_quote->'bonus_preview', '{}'::jsonb),
      'standardized_bonus', coalesce(v_quote->'standardized_bonus', '{}'::jsonb),
      'standardized_bonus_totals', coalesce(v_quote->'standardized_bonus_totals', '{}'::jsonb),
      'submitted_on_game_date', v_today
    ),
    metadata = coalesce(rp.metadata, '{}'::jsonb) || jsonb_build_object(
      'submitted_from_rpc', 'submit_race_preparation_v1',
      'submitted_on_game_date', v_today,
      'idempotency_key', v_effective_idempotency_key
    ),
    updated_at = now()
  where rp.id = v_rp.id;

  -- ------------------------------------------------------------
  -- Create stage-plan shells.
  -- Uses public.race_stages when available.
  -- Your audit confirms race_stages has id, race_id, stage_number, stage_date.
  -- ------------------------------------------------------------

  with stage_source as (
    select
      rs.id as stage_id,
      rs.race_id,
      rs.stage_number,
      rs.stage_date,
      to_jsonb(rs) as stage_profile_json
    from public.race_stages rs
    where rs.race_id = p_race_id

    union all

    select
      null::uuid as stage_id,
      p_race_id as race_id,
      1 as stage_number,
      v_race_start as stage_date,
      jsonb_build_object(
        'fallback', true,
        'reason', 'No race_stages rows found, created one default stage plan shell.'
      ) as stage_profile_json
    where not exists (
      select 1
      from public.race_stages rs2
      where rs2.race_id = p_race_id
    )
  )
  insert into public.race_stage_plans (
    race_preparation_id,
    race_id,
    stage_id,
    stage_number,
    stage_date,
    status,
    opens_on_game_date,
    locks_on_game_date,
    stage_objective,
    team_strategy,
    risk_level,
    stage_profile_snapshot_json,
    metadata
  )
  select
    v_rp.id,
    ss.race_id,
    ss.stage_id,
    ss.stage_number,
    ss.stage_date,
    'draft',
    ss.stage_date - 4,
    ss.stage_date - 1,
    'balanced',
    'balanced',
    'normal',
    ss.stage_profile_json,
    jsonb_build_object(
      'created_by_submit_rpc', true,
      'created_on_game_date', v_today
    )
  from stage_source ss
  on conflict (race_preparation_id, stage_number)
  do update set
    race_id = excluded.race_id,
    stage_id = excluded.stage_id,
    stage_date = excluded.stage_date,
    opens_on_game_date = excluded.opens_on_game_date,
    locks_on_game_date = excluded.locks_on_game_date,
    stage_profile_snapshot_json = excluded.stage_profile_snapshot_json,
    metadata = race_stage_plans.metadata || excluded.metadata,
    updated_at = now()
  where race_stage_plans.status = 'draft';

  if private.registration_v2_enabled(p_race_id) then
    perform private.registration_v2_stage_shells(v_rp.id,p_race_id);
  end if;
  select count(*)
  into v_stage_count
  from public.race_stage_plans
  where race_preparation_id = v_rp.id;

  return jsonb_build_object(
    'success', true,
    'race_preparation_id', v_rp.id,
    'race_id', p_race_id,
    'club_id', p_club_id,
    'race_name', v_race_name,
    'status', 'submitted',
    'startlist_status', 'submitted',
    'current_game_date', v_today,
    'rider_submission_deadline_on', v_deadline_on,
    'rider_count', coalesce(array_length(v_rider_ids, 1), 0),
    'staff_count', coalesce(array_length(v_staff_ids, 1), 0),
    'stage_plan_count', v_stage_count,
    'total_cost_cash', v_total_cost,
    'finance_transaction_id', v_finance_transaction_id,
    'cost_breakdown', v_cost_breakdown,
    'bonus_preview', coalesce(v_quote->'bonus_preview', '{}'::jsonb),
    'standardized_bonus', coalesce(v_quote->'standardized_bonus', '{}'::jsonb),
    'standardized_bonus_totals', coalesce(v_quote->'standardized_bonus_totals', '{}'::jsonb),
    'message', 'Race Plan submitted successfully.'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.reopen_race_preparation_for_edit_v1(p_race_id uuid, p_club_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date;
  v_now_game timestamp without time zone;
  v_exact_deadline timestamp without time zone;
  v_race_start date;
  v_deadline date;
  v_prep_id uuid;
  v_before jsonb;
  v_after jsonb;
  v_sql text;
  v_set_clauses text[] := array[]::text[];
begin
  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to access this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  v_today := coalesce(v_today, current_date);
  v_now_game := public.get_current_game_timestamp()::timestamp without time zone;

  select
    r.start_date,
    coalesce(
      rer.rider_submission_deadline,
      public.make_game_rule_date_v1(
        rer.rider_submission_deadline_season_number,
        rer.rider_submission_deadline_month_number,
        rer.rider_submission_deadline_day_number
      ),
      r.start_date - 3
    )
  into v_race_start, v_deadline
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  where r.id = p_race_id;

  if v_race_start is null then
    raise exception 'Race not found';
  end if;

  if private.registration_v2_enabled(p_race_id) then
    raise exception 'Registration v2 Race Plans remain drafts until their final lock and cannot be reopened after finalization.';
  end if;
  v_exact_deadline := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);
  if v_exact_deadline is not null then
    if v_now_game >= v_exact_deadline then
      raise exception 'Cannot reopen Race Plan after rider deadline %. Current game time is %.', v_exact_deadline, v_now_game;
    end if;
  elsif v_today > v_deadline then
    raise exception 'Cannot reopen Race Plan after rider deadline %. Current game date is %.', v_deadline, v_today;
  end if;

  if v_today >= v_race_start then
    raise exception 'Cannot reopen Race Plan on or after race start %. Current game date is %.', v_race_start, v_today;
  end if;

  select rp.id, to_jsonb(rp)
  into v_prep_id, v_before
  from public.race_preparations rp
  where rp.race_id = p_race_id
    and rp.club_id = p_club_id
  for update;

  if v_prep_id is null then
    raise exception 'Race Preparation row not found for this race and club.';
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'status'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'status = ''draft''');
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'startlist_status'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'startlist_status = ''draft''');
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'submitted_at'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'submitted_at = null');
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'submitted_game_ts'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'submitted_game_ts = null');
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'locked_at'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'locked_at = null');
  end if;

  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'race_preparations'
      and column_name = 'updated_at'
  ) then
    v_set_clauses := array_append(v_set_clauses, 'updated_at = now()');
  end if;

  if array_length(v_set_clauses, 1) is null then
    raise exception 'No editable status columns found on race_preparations.';
  end if;

  v_sql := format(
    'update public.race_preparations set %s where id = $1 returning to_jsonb(race_preparations.*)',
    array_to_string(v_set_clauses, ', ')
  );

  execute v_sql
  into v_after
  using v_prep_id;

  return jsonb_build_object(
    'success', true,
    'race_preparation_id', v_prep_id,
    'race_id', p_race_id,
    'club_id', p_club_id,
    'before', v_before,
    'after', v_after
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.save_race_stage_plan_v1_legacy_before_tt_native(p_club_id uuid, p_race_preparation_id uuid, p_race_id uuid, p_stage_id uuid DEFAULT NULL::uuid, p_stage_number integer DEFAULT NULL::integer, p_team_tactic_json jsonb DEFAULT '{"plan": "balanced", "notes": ""}'::jsonb, p_rider_roles_json jsonb DEFAULT '{}'::jsonb, p_rider_equipment_json jsonb DEFAULT '{}'::jsonb, p_rider_individual_tactics_json jsonb DEFAULT '{}'::jsonb, p_rider_supplies_json jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_stage_plan_id uuid;
  v_stage_date date;
  v_stage_status text;
  v_stage_json jsonb := '{}'::jsonb;
  v_race_name text;
  v_stage_number integer;
  v_today date;
  v_now_game_ts timestamp;
  v_stage_start_ts timestamp;
  v_lock_ts timestamp;
  v_hour integer := 0;
  v_minute integer := 0;
  v_invalid_role text;
  v_invalid_individual_command text;
  v_unknown_rider_id uuid;
begin
  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if p_race_preparation_id is null then
    raise exception 'race_preparation_id is required';
  end if;

  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_stage_id is null and p_stage_number is null then
    raise exception 'stage_id or stage_number is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to access this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  select public.get_current_game_timestamp()
  into v_now_game_ts;

  v_today := coalesce(v_today, current_date);
  v_now_game_ts := coalesce(v_now_game_ts, now()::timestamp);

  if private.registration_v2_enabled(p_race_id) then
    perform 1 from public.race_team_entries where race_id=p_race_id and club_id=p_club_id and status='accepted' for update;
    if not found then raise exception 'Accepted entry required'; end if;
    v_now_game_ts:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    if v_now_game_ts IS NULL OR public.get_exact_rider_submission_deadline_game_at_v1(p_race_id) IS NULL then
      raise exception 'Authoritative race clock or lock not available';
    end if;
  end if;
  select r.name
  into v_race_name
  from public.races r
  where r.id = p_race_id;

  if not exists (
    select 1
    from public.race_preparations rp
    where rp.id = p_race_preparation_id
      and rp.club_id = p_club_id
      and rp.race_id = p_race_id
      and ((rp.status in ('submitted', 'locked', 'sent_to_engine') and rp.startlist_status in ('submitted', 'locked', 'sent_to_engine'))
        or (private.registration_v2_enabled(p_race_id) and rp.status='draft' and rp.startlist_status='draft'))
  ) then
    raise exception 'Race Plan must be submitted before Stage Plan can be saved.';
  end if;

  select
    rsp.id,
    rsp.stage_date,
    rsp.status,
    rsp.stage_number,
    coalesce(to_jsonb(rs), '{}'::jsonb)
  into
    v_stage_plan_id,
    v_stage_date,
    v_stage_status,
    v_stage_number,
    v_stage_json
  from public.race_stage_plans rsp
  left join public.race_stages rs
    on rs.id = rsp.stage_id
  where rsp.race_preparation_id = p_race_preparation_id
    and rsp.race_id = p_race_id
    and (
      (p_stage_id is not null and rsp.stage_id = p_stage_id)
      or (p_stage_id is null and rsp.stage_number = p_stage_number)
      or (p_stage_id is not null and rsp.stage_id is null and rsp.stage_number = p_stage_number)
    )
  order by rsp.stage_number
  limit 1
  for update of rsp;

  if v_stage_plan_id is null then
    raise exception 'Stage Plan row not found for this race preparation.';
  end if;

  if private.registration_v2_enabled(p_race_id) then
    if v_stage_json->>'stage_date' is null or v_stage_json->>'planned_start_hour_number' is null then
      raise exception 'Authoritative stage start not available';
    end if;
    v_stage_date := (v_stage_json->>'stage_date')::date;
  end if;

  v_stage_date := coalesce(
    v_stage_date,
    nullif(v_stage_json->>'stage_date', '')::date,
    v_today
  );

  v_hour := coalesce(
    nullif(v_stage_json->>'planned_start_hour_number', '')::integer,
    nullif(v_stage_json->>'planned_start_hour', '')::integer,
    nullif(v_stage_json->>'start_hour', '')::integer,
    0
  );

  v_minute := coalesce(
    nullif(v_stage_json->>'planned_start_minute', '')::integer,
    nullif(v_stage_json->>'start_minute', '')::integer,
    0
  );

  v_hour := greatest(0, least(23, v_hour));
  v_minute := greatest(0, least(59, v_minute));

  v_stage_start_ts :=
    v_stage_date::timestamp
    + make_interval(hours => v_hour, mins => v_minute);

  v_lock_ts := v_stage_start_ts - interval '3 hours';
  -- The lineup lock does not close tactics for this or later stages.

  if v_now_game_ts >= v_lock_ts then
    raise exception
      'Stage Plan locked. This stage starts in less than 3 hours, so changes can no longer be saved.';
  end if;

  select value
  into v_invalid_role
  from jsonb_each_text(coalesce(p_rider_roles_json, '{}'::jsonb)) role_item(key, value)
  where value not in (
    'team_leader_gc',
    'sprinter',
    'lead_out_rider',
    'sprint_train_rider',
    'climber',
    'mountain_domestique',
    'helper_domestique',
    'breakaway_rider',
    'breakaway_chaser',
    'rouleur',
    'protected_rider',
    'free_role'
  )
  limit 1;

  if v_invalid_role is not null then
    raise exception 'Invalid stage rider role: %', v_invalid_role;
  end if;

  select phase_value->>'command'
  into v_invalid_individual_command
  from jsonb_each(coalesce(p_rider_individual_tactics_json, '{}'::jsonb)) rider_item(rider_key, rider_value)
  cross join lateral jsonb_each(
    case
      when jsonb_typeof(rider_item.rider_value) = 'object' then rider_item.rider_value
      else '{}'::jsonb
    end
  ) phase_item(phase_key, phase_value)
  where coalesce(phase_value->>'command', '') not in (
    'follow_team_plan',
    'protect_leader',
    'conserve_energy',
    'stay_near_front',
    'control_tempo',
    'chase_breakaway',
    'attack',
    'join_breakaway',
    'lead_out',
    'sprint',
    'climb_hard',
    'avoid_risks'
  )
  limit 1;

  if v_invalid_individual_command is not null then
    raise exception 'Invalid individual tactic command: %', v_invalid_individual_command;
  end if;

  with rider_keys as (
    select key::uuid as rider_id
    from jsonb_object_keys(coalesce(p_rider_roles_json, '{}'::jsonb)) key

    union

    select key::uuid as rider_id
    from jsonb_object_keys(coalesce(p_rider_equipment_json, '{}'::jsonb)) key

    union

    select key::uuid as rider_id
    from jsonb_object_keys(coalesce(p_rider_individual_tactics_json, '{}'::jsonb)) key

    union

    select key::uuid as rider_id
    from jsonb_object_keys(coalesce(p_rider_supplies_json, '{}'::jsonb)) key
  )
  select rk.rider_id
  into v_unknown_rider_id
  from rider_keys rk
  where not exists (
    select 1
    from public.race_preparation_riders rpr
    where rpr.race_preparation_id = p_race_preparation_id
      and rpr.rider_id = rk.rider_id
  )
  limit 1;

  if v_unknown_rider_id is not null then
    raise exception 'Rider % is not part of this submitted Race Plan.', v_unknown_rider_id;
  end if;

  update public.race_stage_plans rsp
  set
    team_strategy = coalesce(nullif(p_team_tactic_json->>'plan', ''), 'balanced'),
    rider_equipment_json = coalesce(p_rider_equipment_json, '{}'::jsonb),
    rider_roles_json = coalesce(p_rider_roles_json, '{}'::jsonb),
    team_tactic_json = coalesce(p_team_tactic_json, '{"plan":"balanced","notes":""}'::jsonb),
    rider_individual_tactics_json = coalesce(p_rider_individual_tactics_json, '{}'::jsonb),
    rider_supplies_json = coalesce(p_rider_supplies_json, '{}'::jsonb),
    last_saved_at = now(),
    last_saved_game_ts = v_now_game_ts,
    metadata = coalesce(rsp.metadata, '{}'::jsonb) || jsonb_build_object(
      'stage_plan_saved_from_rpc', 'save_race_stage_plan_v1',
      'last_saved_on_game_date', v_today,
      'lock_game_ts', v_lock_ts,
      'stage_start_game_ts', v_stage_start_ts,
      'role_engine_contract', jsonb_build_object(
        'team_leader_gc', 'GC protected leader',
        'sprinter', 'contests intermediate and finish sprints',
        'lead_out_rider', 'final sprint helper',
        'sprint_train_rider', 'early sprint train support',
        'climber', 'contests KOM and climbing sections',
        'mountain_domestique', 'climbing helper',
        'helper_domestique', 'general helper and protection',
        'breakaway_rider', 'tries to join or create breakaway',
        'breakaway_chaser', 'chases dangerous breakaways',
        'rouleur', 'flat/rolling tempo and wind protection',
        'protected_rider', 'safe main-group protected rider',
        'free_role', 'neutral opportunistic role'
      ),
      'individual_tactic_engine_contract', jsonb_build_object(
        'follow_team_plan', 'uses team tactic and rider role',
        'protect_leader', 'protects leader or protected rider',
        'conserve_energy', 'sheltered lower-effort riding',
        'stay_near_front', 'keeps position near front',
        'control_tempo', 'rides on front to control pace',
        'chase_breakaway', 'chases breakaway moves',
        'attack', 'tries an attacking move',
        'join_breakaway', 'tries to enter or follow breakaway',
        'lead_out', 'supports sprint launch',
        'sprint', 'contests sprint or finish',
        'climb_hard', 'increases effort on climbs',
        'avoid_risks', 'prioritizes safety and group finish'
      )
    ),
    updated_at = now()
  where rsp.id = v_stage_plan_id;

  return jsonb_build_object(
    'success', true,
    'race_stage_plan_id', v_stage_plan_id,
    'race_preparation_id', p_race_preparation_id,
    'race_id', p_race_id,
    'race_name', v_race_name,
    'stage_id', p_stage_id,
    'stage_number', v_stage_number,
    'status', v_stage_status,
    'locked', false,
    'lock_game_ts', v_lock_ts,
    'stage_start_game_ts', v_stage_start_ts,
    'last_saved_at', now(),
    'last_saved_game_ts', v_now_game_ts,
    'message', 'Stage Plan saved successfully.'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.quote_race_preparation_v1(p_race_id uuid, p_club_id uuid, p_rider_ids uuid[] DEFAULT '{}'::uuid[], p_staff_ids uuid[] DEFAULT '{}'::uuid[], p_asset_assignments jsonb DEFAULT '[]'::jsonb, p_supply_reservations jsonb DEFAULT '{}'::jsonb, p_default_equipment_setup_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_today date;
  v_v2_now timestamp;
  v_v2_lock timestamp;
  v_v2_start timestamp;
  v_v2_finalizer boolean := false;
  v_v2_window_closed boolean := false;

  v_race jsonb;
  v_rules jsonb;
  v_entry jsonb;
  v_policies jsonb;

  v_race_start date;
  v_race_end date;
  v_race_days integer;
  v_setup_opens_on date;
  v_deadline_on date;

  v_min_riders integer;
  v_max_riders integer;
  v_rider_count integer;
  v_staff_count integer;
  v_asset_count integer;

  v_rider_validation jsonb := '[]'::jsonb;
  v_staff_validation jsonb := '[]'::jsonb;
  v_asset_validation jsonb := '[]'::jsonb;
  v_supply_validation jsonb := '[]'::jsonb;

  v_invalid_riders integer := 0;
  v_invalid_staff integer := 0;
  v_invalid_assets integer := 0;
  v_invalid_supplies integer := 0;

  v_errors jsonb := '[]'::jsonb;
  v_warnings jsonb := '[]'::jsonb;

  v_flight_base bigint := 120;
  v_hotel_per_day bigint := 70;
  v_ground_base bigint := 60;

  -- Central Team Policy trip-cost model for race booking-time quote.
  v_destination_country_code text;
  v_destination_region_name text;
  v_trip_estimate record;
  v_policy_travel_total bigint := 0;
  v_policy_accommodation_total bigint := 0;
  v_policy_logistics_total bigint := 0;
  v_policy_staff_accommodation_total bigint := 0;
  v_headcount integer := 0;
  v_staff_travel_share bigint := 0;

  v_participation_cost bigint := 0;
  v_rider_travel_cost bigint := 0;
  v_staff_travel_cost bigint := 0;
  v_asset_transport_cost bigint := 0;
  v_supplies_cost bigint := 0;
  v_operations_cost bigint := 0;
  v_total_cost bigint := 0;

  v_is_valid boolean := true;
begin
  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to read this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  v_today := coalesce(v_today, current_date);

  select
    to_jsonb(r),
    to_jsonb(rer),
    to_jsonb(rte)
  into
    v_race,
    v_rules,
    v_entry
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  left join public.race_team_entries rte
    on rte.race_id = r.id
   and rte.club_id = p_club_id
  where r.id = p_race_id;

  if v_race is null then
    raise exception 'Race not found';
  end if;

  if v_entry is null or coalesce(v_entry->>'status', '') <> 'accepted' then
    v_errors := v_errors || jsonb_build_array(
      'Club does not have an accepted entry for this race.'
    );
  end if;

  v_race_start := (v_race->>'start_date')::date;
  v_race_end := (v_race->>'end_date')::date;
  v_race_days := greatest((v_race_end - v_race_start + 1), 1);

  if private.registration_v2_enabled(p_race_id) then
    v_v2_now := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    v_v2_lock := public.get_exact_rider_submission_deadline_game_at_v1(p_race_id);
    v_v2_start := private.registration_v2_stage1_at(p_race_id);
    v_v2_finalizer := coalesce(current_setting('request.jwt.claim.role',true),'') = 'service_role'
      AND auth.uid() IS NULL;
    v_v2_window_closed := private.registration_v2_quote_closed(v_v2_now,v_v2_lock,v_v2_start,v_v2_finalizer);
    v_setup_opens_on := v_today;
  else
    v_setup_opens_on := v_race_start - 15;
  end if;

  v_deadline_on :=
    coalesce(
      nullif(v_rules->>'rider_submission_deadline', '')::date,
      v_race_start - 3
    );

  v_min_riders :=
    coalesce(nullif(v_rules->>'min_riders_per_team', '')::integer, 0);

  v_max_riders :=
    coalesce(nullif(v_rules->>'max_riders_per_team', '')::integer, 99);

  v_rider_count := coalesce(array_length(p_rider_ids, 1), 0);
  v_staff_count := coalesce(array_length(p_staff_ids, 1), 0);

  select coalesce(count(*), 0)
  into v_asset_count
  from jsonb_array_elements(coalesce(p_asset_assignments, '[]'::jsonb));

  -- ------------------------------------------------------------
  -- Policy snapshot
  -- ------------------------------------------------------------

  select coalesce(to_jsonb(ctp), '{}'::jsonb)
  into v_policies
  from public.club_team_policies ctp
  where ctp.club_id = p_club_id;

  v_policies := coalesce(v_policies, '{}'::jsonb);

  -- ------------------------------------------------------------
  -- Window validation
  -- ------------------------------------------------------------

  if v_today < v_setup_opens_on then
    v_errors := v_errors || jsonb_build_array(
      'Race Package is not open yet.'
    );
  end if;

  if (private.registration_v2_enabled(p_race_id) and v_v2_window_closed)
    or (not private.registration_v2_enabled(p_race_id) and v_today > v_deadline_on) then
    v_errors := v_errors || jsonb_build_array(
      'Rider submission deadline has passed.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Rider validation
  -- ------------------------------------------------------------

  if v_rider_count < v_min_riders or v_rider_count > v_max_riders then
    v_errors := v_errors || jsonb_build_array(
      format(
        'Selected rider count %s is outside allowed range %s-%s.',
        v_rider_count,
        v_min_riders,
        v_max_riders
      )
    );
  end if;

  with selected_riders as (
    select unnest(p_rider_ids) as rider_id
  ),
  rider_checks as (
    select
      sr.rider_id,
      cr.club_id is not null as belongs_to_club,
      r.id is not null as rider_exists,
      coalesce(r.availability_status::text, 'fit') as availability_status,
      coalesce(r.fatigue, 0) as fatigue,
      exists (
        select 1
        from public.rider_health_cases rhc
        where rhc.rider_id = sr.rider_id
          and rhc.status in ('active', 'recovering')
          and rhc.selection_blocked = true
      ) as has_blocking_health_case,
      exists (
        select 1
        from public.race_preparation_riders rpr
        join public.race_preparations rp
          on rp.id = rpr.race_preparation_id
        join public.races other_race
          on other_race.id = rp.race_id
        where rpr.rider_id = sr.rider_id
          and rp.club_id = p_club_id
          and rp.race_id <> p_race_id
          and rp.status in ('submitted', 'locked', 'auto_defaulted', 'sent_to_engine')
          and other_race.start_date <= v_race_end
          and other_race.end_date >= v_race_start
      ) as has_overlapping_race
    from selected_riders sr
    left join public.club_riders cr
      on cr.rider_id = sr.rider_id
     and cr.club_id = public.race_prep_effective_rider_club_id_v1(p_club_id)
    left join public.riders r
      on r.id = sr.rider_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'rider_id', rider_id,
        'belongs_to_club', belongs_to_club,
        'rider_exists', rider_exists,
        'availability_status', availability_status,
        'fatigue', fatigue,
        'has_blocking_health_case', has_blocking_health_case,
        'has_overlapping_race', has_overlapping_race,
        'is_valid',
          rider_exists
          and belongs_to_club
          and availability_status not in ('injured', 'sick')
          and not has_blocking_health_case
          and not has_overlapping_race
      )
      order by rider_id
    ),
    '[]'::jsonb
  )
  into v_rider_validation
  from rider_checks;

  select count(*)
  into v_invalid_riders
  from jsonb_array_elements(v_rider_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_riders > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected rider(s) are not eligible.', v_invalid_riders)
    );
  end if;

  -- ------------------------------------------------------------
  -- Staff validation
  -- Allowed race staff only:
  -- sport_director, team_doctor, physio, mechanic
  -- ------------------------------------------------------------

  with selected_staff as (
    select unnest(p_staff_ids) as staff_id
  ),
  staff_checks as (
    select
      ss.staff_id,
      cs.club_id is not null as belongs_to_club,
      cs.is_active,
      cs.role_type,
      cs.staff_name,
      cs.salary_weekly,
      cs.role_type in ('sport_director', 'team_doctor', 'physio', 'mechanic') as allowed_race_role
    from selected_staff ss
    left join public.club_staff cs
      on cs.id = ss.staff_id
     and cs.club_id = p_club_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'staff_id', staff_id,
        'staff_name', staff_name,
        'role_type', role_type,
        'belongs_to_club', belongs_to_club,
        'is_active', is_active,
        'allowed_race_role', allowed_race_role,
        'salary_weekly', salary_weekly,
        'is_valid',
          belongs_to_club
          and coalesce(is_active, false)
          and allowed_race_role
      )
      order by role_type, staff_name
    ),
    '[]'::jsonb
  )
  into v_staff_validation
  from staff_checks;

  select count(*)
  into v_invalid_staff
  from jsonb_array_elements(v_staff_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_staff > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected staff member(s) are not valid race staff.', v_invalid_staff)
    );
  end if;

  if not exists (
    select 1
    from jsonb_array_elements(v_staff_validation) x
    where x->>'role_type' = 'sport_director'
      and coalesce((x->>'is_valid')::boolean, false) = true
  ) then
    v_warnings := v_warnings || jsonb_build_array(
      'No Sport Director selected. Tactics execution may be weaker.'
    );
  end if;

  if not exists (
    select 1
    from jsonb_array_elements(v_staff_validation) x
    where x->>'role_type' = 'mechanic'
      and coalesce((x->>'is_valid')::boolean, false) = true
  ) then
    v_warnings := v_warnings || jsonb_build_array(
      'No Mechanic selected. Mechanical and equipment support may be weaker.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Asset validation
  -- Race-level assets:
  -- team_bus, equipment_van, mobile_workshop, medical_van, team_car.
  -- Assets are only blocked if their current assignment overlaps this race window.
  -- ------------------------------------------------------------

  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(coalesce(p_asset_assignments, '[]'::jsonb)) elem
  ),
  asset_checks as (
    select
      sa.asset_key,
      sa.asset_slot_key,
      sa.asset_id,
      (
        sa.asset_key in ('team_bus', 'equipment_van', 'mobile_workshop', 'medical_van', 'team_car')
        and sa.asset_slot_key in (
          'team_bus',
          'equipment_van',
          'mobile_workshop',
          'medical_van',
          'team_car_1',
          'team_car_2',
          'team_car_3'
        )
        and (
          (sa.asset_key <> 'team_car' and sa.asset_slot_key = sa.asset_key)
          or
          (sa.asset_key = 'team_car' and sa.asset_slot_key in ('team_car_1', 'team_car_2', 'team_car_3'))
        )
        and public.race_prep_asset_is_available_for_window_v1(
          sa.asset_key,
          sa.asset_id,
          p_club_id,
          v_race_start,
          v_race_end
        )
      ) as is_valid
    from selected_assets sa
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'asset_key', asset_key,
        'asset_slot_key', asset_slot_key,
        'asset_id', asset_id,
        'is_valid', is_valid
      )
      order by asset_slot_key
    ),
    '[]'::jsonb
  )
  into v_asset_validation
  from asset_checks;

  select count(*)
  into v_invalid_assets
  from jsonb_array_elements(v_asset_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_assets > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected asset(s) are not available, not valid, or already assigned to an overlapping race.', v_invalid_assets)
    );
  end if;

  if v_asset_count = 0 then
    v_warnings := v_warnings || jsonb_build_array(
      'No race-level assets selected.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Default equipment setup validation
  -- ------------------------------------------------------------

  if p_default_equipment_setup_id is not null
     and not exists (
       select 1
       from public.club_equipment_setup_presets cesp
       where cesp.id = p_default_equipment_setup_id
         and cesp.club_id = p_club_id
     )
  then
    v_errors := v_errors || jsonb_build_array(
      'Default equipment setup does not belong to this club.'
    );
  end if;

  -- ------------------------------------------------------------

  -- ------------------------------------------------------------
  -- Policy-based cost model v2
  --
  -- Booking-time race policy costs.
  -- No day-1 policy charging is used.
  --
  -- The race quote now uses the central Team Policy trip estimator:
  --   get_team_policy_trip_cost_estimate(...)
  --
  -- submit_race_preparation_v1() already charges the final total
  -- once when the Race Plan is submitted/finalized.
  -- ------------------------------------------------------------

  v_participation_cost :=
    coalesce(nullif(v_rules->>'participation_fee_cash', '')::bigint, 0);

  v_destination_country_code :=
    nullif(
      coalesce(
        v_race->>'country_code',
        v_race->>'host_country_code'
      ),
      ''
    );

  v_destination_region_name :=
    nullif(
      coalesce(
        v_race->'metadata'->>'region',
        v_race->>'region'
      ),
      ''
    );

  select *
  into v_trip_estimate
  from public.get_team_policy_trip_cost_estimate(
    p_club_id,
    coalesce(v_destination_country_code, ''),
    coalesce(v_destination_region_name, ''),
    v_race_days,
    v_rider_count,
    v_staff_count
  );

  v_policy_travel_total :=
    coalesce(v_trip_estimate.travel_cost_total, 0)::bigint;

  v_policy_accommodation_total :=
    coalesce(v_trip_estimate.accommodation_cost_total, 0)::bigint;

  v_policy_logistics_total :=
    coalesce(v_trip_estimate.logistics_cost_total, 0)::bigint;

  v_policy_staff_accommodation_total :=
    coalesce(v_trip_estimate.staff_accommodation_cost_total, 0)::bigint;

  /*
    Existing race_preparations columns are:
      travel_cost_cash
      staff_travel_cost_cash
      operations_cost_cash

    The central policy estimator returns cleaner policy components:
      travel
      rider accommodation
      logistics
      staff accommodation

    To stay backward-compatible with existing columns:
      - rider_travel_cost_cash receives rider share of travel + rider accommodation
      - staff_travel_cost_cash receives staff share of travel + staff accommodation
      - operations_cost_cash receives logistics
  */

  v_headcount := greatest(v_rider_count + v_staff_count, 1);

  v_staff_travel_share :=
    case
      when v_staff_count > 0 then
        round(
          (v_policy_travel_total::numeric * v_staff_count::numeric)
          / v_headcount::numeric
        )::bigint
      else 0
    end;

  v_rider_travel_cost :=
    greatest(v_policy_travel_total - v_staff_travel_share, 0)
    + v_policy_accommodation_total;

  v_staff_travel_cost :=
    v_staff_travel_share
    + v_policy_staff_accommodation_total;

  v_asset_transport_cost := public.race_asset_transport_cost_for_club_v2(p_club_id, coalesce(v_destination_country_code, ''), coalesce(p_asset_assignments, '[]'::jsonb), v_race_days);

  v_supplies_cost := 0;

  v_operations_cost :=
    v_policy_logistics_total;

  v_total_cost :=
    v_participation_cost
    + v_rider_travel_cost
    + v_staff_travel_cost
    + v_asset_transport_cost
    + v_supplies_cost
    + v_operations_cost;

  v_is_valid := jsonb_array_length(v_errors) = 0;

  return jsonb_build_object(
    'is_valid', v_is_valid,
    'current_game_date', v_today,

    'race_id', p_race_id,
    'club_id', p_club_id,
    'entry', v_entry,
    'race', v_race,
    'entry_rules', v_rules,

    'race_window', jsonb_build_object(
      'setup_opens_on', v_setup_opens_on,
      'rider_submission_deadline_on', v_deadline_on,
      'rider_submission_deadline_game_at', v_v2_lock,
      'race_start', v_race_start,
      'race_end', v_race_end,
      'race_days', v_race_days,
      'status',
        case
          when v_today < v_setup_opens_on then 'not_open'
          when private.registration_v2_enabled(p_race_id) and v_v2_window_closed then 'closed'
          when not private.registration_v2_enabled(p_race_id) and v_today > v_deadline_on then 'closed'
          else 'open'
        end
    ),

    'rider_rules', jsonb_build_object(
      'min_riders', v_min_riders,
      'max_riders', v_max_riders,
      'selected_riders', v_rider_count
    ),

    'rider_validation', v_rider_validation,
    'staff_validation', v_staff_validation,
    'asset_validation', v_asset_validation,
    'supply_validation', v_supply_validation,

    'team_policies_snapshot', v_policies,

    'cost_breakdown', jsonb_build_object(
      'participation_cost_cash', v_participation_cost,
      'rider_travel_cost_cash', v_rider_travel_cost,
      'staff_travel_cost_cash', v_staff_travel_cost,
      'asset_transport_cost_cash', v_asset_transport_cost,
      'supplies_cost_cash', v_supplies_cost,
      'operations_cost_cash', v_operations_cost,
      'policy_travel_cost_cash', v_policy_travel_total,
      'policy_accommodation_cost_cash', v_policy_accommodation_total,
      'policy_logistics_cost_cash', v_policy_logistics_total,
      'policy_staff_accommodation_cost_cash', v_policy_staff_accommodation_total,
      'policy_trip_total_cost_cash',
        v_policy_travel_total
        + v_policy_accommodation_total
        + v_policy_logistics_total
        + v_policy_staff_accommodation_total,
      'total_cost_cash', v_total_cost
    ),

    'errors', v_errors,
    'warnings', v_warnings
  );
end;
$function$;

COMMIT;
