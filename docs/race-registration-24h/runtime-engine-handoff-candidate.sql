-- DRAFT ONLY. Install after runtime-finalizer-candidate.sql on isolated full-schema DB.
BEGIN;
DO $baseline$
BEGIN
 IF md5(pg_get_functiondef('public.finalize_race_startlist_captains_v1(uuid)'::regprocedure)) IS DISTINCT FROM 'a5f3bb221bdabafe1b1341b2808cbe8c' THEN RAISE EXCEPTION 'Registration v2 engine baseline changed: finalize_race_startlist_captains_v1'; END IF;
 IF md5(pg_get_functiondef('public.race_engine_get_stage_rider_inputs_v1(uuid)'::regprocedure)) IS DISTINCT FROM '721644516704eb9722e3a074fd03e560' THEN RAISE EXCEPTION 'Registration v2 engine baseline changed: race_engine_get_stage_rider_inputs_v1'; END IF;
 IF md5(pg_get_functiondef('public.race_startlist_engine_readiness_v1(uuid)'::regprocedure)) IS DISTINCT FROM '7955a29af897efd7d42c942c4cb6ab21' THEN RAISE EXCEPTION 'Registration v2 engine baseline changed: race_startlist_engine_readiness_v1'; END IF;
 IF md5(pg_get_functiondef('public.race_startlist_engine_self_heal_v1(uuid)'::regprocedure)) IS DISTINCT FROM '4743a4e27956fc8983fbf9a8d476d972' THEN RAISE EXCEPTION 'Registration v2 engine baseline changed: race_startlist_engine_self_heal_v1'; END IF;
 IF md5(pg_get_functiondef('public.repair_race_startlist_consistency_v1(uuid)'::regprocedure)) IS DISTINCT FROM '4b4c53b6034cc8d797510a1eb21f23d6' THEN RAISE EXCEPTION 'Registration v2 engine baseline changed: repair_race_startlist_consistency_v1'; END IF;
END $baseline$;
CREATE OR REPLACE FUNCTION private.registration_v2_pending_human_preparations(p_race_id uuid)
RETURNS integer LANGUAGE sql STABLE SET search_path TO 'public','private','pg_temp' AS $$
 SELECT count(*)::integer FROM public.race_team_entries e JOIN public.clubs c ON c.id=e.club_id
 WHERE e.race_id=p_race_id AND e.status IN ('accepted','confirmed') AND e.missed_startlist_at IS NULL
 AND NOT coalesce(e.is_ai_filler,false) AND e.entry_source='user' AND c.owner_user_id IS NOT NULL AND c.club_type='main'
 AND NOT EXISTS(SELECT 1 FROM public.race_preparations p WHERE p.race_id=e.race_id AND p.club_id=e.club_id
 AND p.status IN ('submitted','locked','sent_to_engine') AND p.startlist_status IN ('submitted','locked','sent_to_engine'))
$$;
REVOKE ALL ON FUNCTION private.registration_v2_pending_human_preparations(uuid) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION public.finalize_race_startlist_captains_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_preparation record;

  v_ai_repair jsonb;
  v_ai_assignment jsonb;
  v_captain_assignment jsonb;

  v_min_riders integer := 0;
  v_max_riders integer := 999;

  v_expected_team_count integer := 0;
  v_missing_team_count integer := 0;
  v_invalid_size_team_count integer := 0;
  v_invalid_captain_team_count integer := 0;
  v_rider_count integer := 0;
begin
  -- Never replace a manager's unfinalized plan with a repair-generated startlist.
  IF private.registration_v2_enabled(p_race_id)
     AND private.registration_v2_pending_human_preparations(p_race_id)>0 THEN
    RETURN jsonb_build_object('success',false,'ready',false,'reason','registration_v2_human_preparation_pending','race_id',p_race_id);
  END IF;
  select
    coalesce(rules.min_riders_per_team, 0),
    coalesce(rules.max_riders_per_team, 999)
  into
    v_min_riders,
    v_max_riders
  from public.race_entry_rules rules
  where rules.race_id = p_race_id
  limit 1;

  if not found then
    raise exception
      'Race entry rules were not found for race %',
      p_race_id;
  end if;

  for v_preparation in
    select distinct on (preparation.club_id)
      preparation.id
    from public.race_preparations preparation
    where preparation.race_id = p_race_id
      and (
        coalesce(preparation.status, '') in (
          'submitted', 'locked', 'sent_to_engine'
        )
        or coalesce(preparation.startlist_status, '') in (
          'submitted', 'locked', 'sent_to_engine'
        )
      )
    order by
      preparation.club_id,
      preparation.updated_at desc nulls last,
      preparation.id desc
  loop
    perform public.sync_submitted_race_preparation_to_participants_v1(
      v_preparation.id
    );
  end loop;

  /*
   * Complete AI teams first. Any AI filler team that still cannot reach the
   * minimum rider count is withdrawn and replaced by another eligible AI
   * team. This preserves strict national-team nationality rules instead of
   * inventing or relabelling riders.
   */
  select public.race_replace_unfillable_ai_teams_v1(
    p_race_id,
    10
  )
  into v_ai_repair;

  select public.assign_ai_riders_to_race_v1(p_race_id)
  into v_ai_assignment;

  with expected_teams as (
    select distinct
      coalesce(
        entry.participating_club_id,
        entry.club_id
      ) as team_id
    from public.race_team_entries entry

    left join lateral (
      select
        preparation.status,
        preparation.startlist_status
      from public.race_preparations preparation
      where preparation.race_id = entry.race_id
        and preparation.club_id = entry.club_id
      order by
        preparation.updated_at desc nulls last,
        preparation.id desc
      limit 1
    ) latest_preparation
      on true

    where entry.race_id = p_race_id
      and entry.status in ('accepted', 'confirmed')
      and entry.missed_startlist_at is null
      and coalesce(latest_preparation.status, '')
          <> 'missed_startlist'
      and coalesce(latest_preparation.startlist_status, '')
          <> 'missed_startlist'
  ),
  team_sizes as (
    select
      expected.team_id,
      count(participant.rider_id)::integer as rider_count
    from expected_teams expected
    left join public.race_participant_riders participant
      on participant.race_id = p_race_id
     and participant.team_id = expected.team_id
    group by expected.team_id
  )
  select
    count(*)::integer,
    count(*) filter (where rider_count = 0)::integer,
    count(*) filter (
      where rider_count > 0
        and (
          rider_count < v_min_riders
          or rider_count > v_max_riders
        )
    )::integer
  into
    v_expected_team_count,
    v_missing_team_count,
    v_invalid_size_team_count
  from team_sizes;

  if v_missing_team_count > 0 then
    raise exception
      'Race startlist cannot be finalized: % eligible team(s) in race % still have no participant riders',
      v_missing_team_count,
      p_race_id;
  end if;

  if v_invalid_size_team_count > 0 then
    raise exception
      'Race startlist cannot be finalized: % team(s) in race % are outside the allowed rider-count range %-%',
      v_invalid_size_team_count,
      p_race_id,
      v_min_riders,
      v_max_riders;
  end if;

  select public.race_assign_team_captains_v1(
    p_race_id,
    null,
    true
  )
  into v_captain_assignment;

  with expected_teams as (
    select distinct
      coalesce(
        entry.participating_club_id,
        entry.club_id
      ) as team_id
    from public.race_team_entries entry

    left join lateral (
      select
        preparation.status,
        preparation.startlist_status
      from public.race_preparations preparation
      where preparation.race_id = entry.race_id
        and preparation.club_id = entry.club_id
      order by
        preparation.updated_at desc nulls last,
        preparation.id desc
      limit 1
    ) latest_preparation
      on true

    where entry.race_id = p_race_id
      and entry.status in ('accepted', 'confirmed')
      and entry.missed_startlist_at is null
      and coalesce(latest_preparation.status, '')
          <> 'missed_startlist'
      and coalesce(latest_preparation.startlist_status, '')
          <> 'missed_startlist'
  ),
  captain_check as (
    select
      expected.team_id,

      count(participant.rider_id) filter (
        where public.race_role_is_captain_v1(
          participant.role_snapshot
        )
      )::integer as captain_count,

      min(participant.start_number) as first_team_start_number,

      min(participant.start_number) filter (
        where public.race_role_is_captain_v1(
          participant.role_snapshot
        )
      ) as captain_start_number

    from expected_teams expected

    left join public.race_participant_riders participant
      on participant.race_id = p_race_id
     and participant.team_id = expected.team_id

    group by expected.team_id
  )
  select count(*)::integer
  into v_invalid_captain_team_count
  from captain_check
  where captain_count <> 1
     or captain_start_number
        is distinct from first_team_start_number;

  if v_invalid_captain_team_count > 0 then
    raise exception
      'Race startlist captain validation failed for % team(s) in race %',
      v_invalid_captain_team_count,
      p_race_id;
  end if;

  select count(*)::integer
  into v_rider_count
  from public.race_participant_riders participant
  where participant.race_id = p_race_id;

  update public.races race
  set
    metadata =
      coalesce(race.metadata, '{}'::jsonb)
      || jsonb_build_object(
        'race_startlist_captains_finalized', true,
        'race_startlist_captains_finalized_at', now(),
        'race_startlist_captain_model_version',
          'profile_skill_score_v2',
        'race_startlist_expected_team_count',
          v_expected_team_count,
        'race_startlist_rider_count',
          v_rider_count,
        'captains_pending_rider_deadline', false
      ),
    updated_at = now()
  where race.id = p_race_id;

  return jsonb_build_object(
    'success', true,
    'race_id', p_race_id,
    'expected_team_count', v_expected_team_count,
    'rider_count', v_rider_count,
    'missing_team_count', 0,
    'invalid_size_team_count', 0,
    'invalid_captain_team_count', 0,
    'captains_and_numbers_finalized', true,
    'ai_team_repair', v_ai_repair,
    'ai_assignment', v_ai_assignment,
    'captain_assignment', v_captain_assignment
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.race_engine_get_stage_rider_inputs_v1(p_stage_id uuid)
 RETURNS TABLE(race_id uuid, stage_id uuid, rider_id uuid, team_id uuid, rider_name text, team_name text, role_code text, stage_role text, stage_tactic text, sprint smallint, climbing smallint, time_trial smallint, flat smallint, endurance smallint, recovery smallint, resistance smallint, race_iq smallint, teamwork smallint, overall smallint, morale smallint, fatigue smallint, availability_status text, unavailable_until date, unavailable_reason text, start_stamina numeric, fatigue_before_stage numeric, preparation_id uuid, stage_plan_id uuid, race_preparation_rider_id uuid, race_stage_plan_rider_id uuid, rider_snapshot_json jsonb, availability_snapshot_json jsonb, bonus_snapshot_json jsonb, rider_stage_snapshot_json jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$

with stage_base as (
  select
    stage.id as stage_id,
    stage.race_id,
    stage.stage_number,
    coalesce((race.metadata ->> 'national_championship')::boolean, false)
      as is_national_championship,
    case
      when coalesce((race.metadata ->> 'national_championship')::boolean, false)
       and nullif(race.metadata ->> 'edition_id', '') is not null
      then (race.metadata ->> 'edition_id')::uuid
      else null::uuid
    end as national_championship_edition_id
  from public.race_stages stage
  join public.races race
    on race.id = stage.race_id
  where stage.id = p_stage_id
),

participants as (
  select
    participant.race_id,
    stage.stage_id,
    participant.rider_id,
    participant.team_id,
    case
      when stage.is_national_championship
        then entry.club_id_snapshot
      else participant.team_id
    end as source_club_id,
    participant.rider_name_snapshot,
    case
      when stage.is_national_championship
        then coalesce(participant.rider_name_snapshot, 'Individual rider')
      else participant.team_name_snapshot
    end as team_name_snapshot,
    participant.role_snapshot
  from stage_base stage
  join public.race_participant_riders participant
    on participant.race_id = stage.race_id
  left join public.national_championship_entries entry
    on stage.is_national_championship
   and entry.edition_id = stage.national_championship_edition_id
   and entry.rider_id = participant.rider_id
),

preparation_candidates as (
  select
    preparation.id as preparation_id,
    preparation.race_id,
    preparation.club_id as owner_club_id,

    case
      when private.registration_v2_enabled(preparation.race_id) then coalesce(preparation.participating_club_id,preparation.club_id)
      when nullif(trim(preparation.engine_payload_json ->> 'participating_club_id'), '') ~*
        (
          '^[0-9a-f]{8}-'
          || '[0-9a-f]{4}-'
          || '[0-9a-f]{4}-'
          || '[0-9a-f]{4}-'
          || '[0-9a-f]{12}$'
        )
      then (preparation.engine_payload_json ->> 'participating_club_id')::uuid
      else preparation.club_id
    end as participating_club_id,

    preparation.status,
    preparation.updated_at
  from stage_base stage
  join public.race_preparations preparation
    on preparation.race_id = stage.race_id
),

preparations as (
  select distinct on (
    candidate.race_id,
    candidate.participating_club_id
  )
    candidate.preparation_id,
    candidate.race_id,
    candidate.owner_club_id,
    candidate.participating_club_id
  from preparation_candidates candidate
  order by
    candidate.race_id,
    candidate.participating_club_id,
    case
      when candidate.status = 'submitted' then 0
      else 1
    end,
    candidate.updated_at desc,
    candidate.preparation_id desc
),

stage_plan_candidates as (
  select
    stage_plan.id as stage_plan_id,
    stage_plan.race_preparation_id,
    stage_plan.stage_id,
    stage_plan.stage_number,

    case
      when stage_plan.stage_id = stage.stage_id then 0
      else 1
    end as stage_match_priority

  from public.race_stage_plans stage_plan
  join stage_base stage
    on (
      stage_plan.stage_id = stage.stage_id
      or (
        stage_plan.stage_id is null
        and stage_plan.stage_number = stage.stage_number
      )
    )
),

stage_plans as (
  select distinct on (
    candidate.race_preparation_id
  )
    candidate.stage_plan_id,
    candidate.race_preparation_id,
    candidate.stage_id,
    candidate.stage_number
  from stage_plan_candidates candidate
  order by
    candidate.race_preparation_id,
    candidate.stage_match_priority,
    candidate.stage_plan_id desc
),

input_rows as (
  select
    participant.race_id,
    participant.stage_id,
    participant.rider_id,
    participant.team_id,

    coalesce(
      participant.rider_name_snapshot,
      rider.display_name,
      concat_ws(' ', rider.first_name, rider.last_name)
    ) as rider_name,

    coalesce(
      participant.team_name_snapshot,
      club.name
    ) as team_name,

    coalesce(
      nullif(nullif(stage_plan_rider.stage_role, ''), 'selected'),
      nullif(nullif(preparation_rider.race_role, ''), 'selected'),
      nullif(nullif(participant.role_snapshot, ''), 'selected'),
      nullif(rider.role::text, ''),
      'free_role'
    ) as role_code,

    coalesce(
      nullif(nullif(stage_plan_rider.stage_role, ''), 'selected'),
      'free_role'
    ) as stage_role,

    coalesce(
      nullif(stage_plan_rider.tactic, ''),
      'balanced'
    ) as stage_tactic,

    rider.sprint,
    rider.climbing,
    rider.time_trial,
    rider.flat,
    rider.endurance,
    rider.recovery,
    rider.resistance,
    rider.race_iq,
    rider.teamwork,
    rider.overall,
    rider.morale,
    rider.fatigue,
    rider.availability_status,
    rider.unavailable_until,
    rider.unavailable_reason,

    coalesce(race_condition.race_sharpness, 50)::numeric as race_sharpness,

    greatest(
      -5,
      least(
        5,
        (coalesce(race_condition.race_sharpness, 50)::numeric - 50) * 0.12
      )
    )::numeric as race_sharpness_start_stamina_modifier,

    preparation.preparation_id,
    stage_plan.stage_plan_id,
    preparation_rider.id as race_preparation_rider_id,
    stage_plan_rider.id as race_stage_plan_rider_id,

    coalesce(preparation_rider.rider_snapshot_json, '{}'::jsonb) as rider_snapshot_json,
    coalesce(preparation_rider.availability_snapshot_json, '{}'::jsonb) as availability_snapshot_json,
    coalesce(preparation_rider.bonus_snapshot_json, '{}'::jsonb) as bonus_snapshot_json,
    coalesce(stage_plan_rider.rider_stage_snapshot_json, '{}'::jsonb) as rider_stage_snapshot_json

  from participants participant

  join public.riders rider
    on rider.id = participant.rider_id

  left join public.clubs club
    on club.id = participant.source_club_id

  left join public.rider_race_condition race_condition
    on race_condition.rider_id = participant.rider_id

  left join preparations preparation
    on preparation.race_id = participant.race_id
   and preparation.participating_club_id = participant.source_club_id

  left join public.race_preparation_riders preparation_rider
    on preparation_rider.race_preparation_id = preparation.preparation_id
   and preparation_rider.rider_id = participant.rider_id

  left join stage_plans stage_plan
    on stage_plan.race_preparation_id = preparation.preparation_id

  left join public.race_stage_plan_riders stage_plan_rider
    on stage_plan_rider.race_stage_plan_id = stage_plan.stage_plan_id
   and stage_plan_rider.rider_id = participant.rider_id
)

select
  input_rows.race_id,
  input_rows.stage_id,
  input_rows.rider_id,
  input_rows.team_id,
  input_rows.rider_name,
  input_rows.team_name,
  input_rows.role_code,
  input_rows.stage_role,
  input_rows.stage_tactic,
  input_rows.sprint,
  input_rows.climbing,
  input_rows.time_trial,
  input_rows.flat,
  input_rows.endurance,
  input_rows.recovery,
  input_rows.resistance,
  input_rows.race_iq,
  input_rows.teamwork,
  input_rows.overall,
  input_rows.morale,
  input_rows.fatigue,
  input_rows.availability_status,
  input_rows.unavailable_until,
  input_rows.unavailable_reason,

  greatest(
    1,
    least(
      100,

      100
      - (coalesce(input_rows.fatigue, 0)::numeric * 0.45)

      + (
        greatest(
          coalesce(input_rows.recovery, 50) - 50,
          0
        )::numeric * 0.08
      )

      + case
          when input_rows.availability_status = 'fit' then 0
          when input_rows.availability_status = 'not_fully_fit' then -8
          when input_rows.availability_status = 'sick' then -18
          when input_rows.availability_status = 'injured' then -25
          else -5
        end

      + input_rows.race_sharpness_start_stamina_modifier
    )
  ) as start_stamina,

  coalesce(input_rows.fatigue, 0)::numeric as fatigue_before_stage,

  input_rows.preparation_id,
  input_rows.stage_plan_id,
  input_rows.race_preparation_rider_id,
  input_rows.race_stage_plan_rider_id,

  input_rows.rider_snapshot_json,
  input_rows.availability_snapshot_json,

  input_rows.bonus_snapshot_json
    || jsonb_build_object(
      'race_sharpness_engine_applied', true,
      'race_sharpness_engine_version', '2026-06-19-phase-3a',
      'race_sharpness', input_rows.race_sharpness,
      'race_sharpness_start_stamina_modifier',
        input_rows.race_sharpness_start_stamina_modifier
    ) as bonus_snapshot_json,

  input_rows.rider_stage_snapshot_json
    || jsonb_build_object(
      'race_sharpness_engine_applied', true,
      'race_sharpness_engine_version', '2026-06-19-phase-3a',
      'race_sharpness', input_rows.race_sharpness,
      'race_sharpness_start_stamina_modifier',
        input_rows.race_sharpness_start_stamina_modifier
    ) as rider_stage_snapshot_json

from input_rows

order by
  input_rows.team_id,
  input_rows.rider_name;

$function$;

CREATE OR REPLACE FUNCTION public.race_startlist_engine_readiness_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_current_game_at timestamp without time zone;
  v_team_list_finalized boolean := false;
  v_rider_deadline timestamp without time zone;
  v_min_teams integer := 0;
  v_min_riders integer := 0;
  v_max_riders integer := 999;
  v_eligible_teams integer := 0;
  v_missing_team_snapshots integer := 0;
  v_invalid_rider_sizes integer := 0;
  v_missing_start_numbers integer := 0;
  v_invalid_captains integer := 0;
  v_unexpected_rider_teams integer := 0;
  v_individual_only boolean := false;
  v_ready boolean := false;
  v_pending_human_preparations integer := 0;
  v_reason text := 'unknown';
begin
  if p_race_id is null then
    return jsonb_build_object('ready',false,'reason','race_id_required');
  end if;

  select public.get_current_game_timestamp()::timestamp without time zone
  into v_current_game_at;
  if private.registration_v2_enabled(p_race_id) then
    v_current_game_at := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
    v_pending_human_preparations := private.registration_v2_pending_human_preparations(p_race_id);
  end if;

  select
    lower(coalesce(r.metadata->>'team_list_announcement_finalized','false')) in ('true','1','yes'),
    coalesce(
      rules.rider_submission_deadline_game_at,
      coalesce(
        rules.rider_submission_deadline::date,
        make_date(
          1999 + rules.rider_submission_deadline_season_number::integer,
          rules.rider_submission_deadline_month_number::integer,
          rules.rider_submission_deadline_day_number::integer
        ),
        r.start_date::date - 3
      )::timestamp
    ),
    coalesce(rules.min_teams,0),
    coalesce(rules.min_riders_per_team,0),
    coalesce(rules.max_riders_per_team,999),
    lower(coalesce(r.metadata->>'individual_only','false')) in ('true','1','yes')
  into
    v_team_list_finalized,
    v_rider_deadline,
    v_min_teams,
    v_min_riders,
    v_max_riders,
    v_individual_only
  from public.races r
  join public.race_entry_rules rules on rules.race_id=r.id
  where r.id=p_race_id;

  if not found then
    return jsonb_build_object(
      'ready',false,
      'reason','race_or_entry_rules_not_found',
      'race_id',p_race_id
    );
  end if;

  if v_individual_only then
    with per_participant_unit as (
      select
        coalesce(r.team_id,r.rider_id) as team_id,
        count(r.rider_id)::integer as rider_count,
        count(r.rider_id) filter (
          where public.race_role_is_captain_v1(r.role_snapshot)
        )::integer as captain_count,
        min(r.start_number) as first_team_start_number,
        min(r.start_number) filter (
          where public.race_role_is_captain_v1(r.role_snapshot)
        ) as captain_start_number,
        count(r.rider_id) filter (
          where r.start_number is null
        )::integer as missing_numbers
      from public.race_participant_riders r
      where r.race_id=p_race_id
      group by coalesce(r.team_id,r.rider_id)
    )
    select
      count(*)::integer,
      0::integer,
      count(*) filter (
        where rider_count < v_min_riders
           or rider_count > v_max_riders
      )::integer,
      coalesce(sum(missing_numbers),0)::integer,
      count(*) filter (
        where captain_count <> 1
           or captain_start_number is distinct from first_team_start_number
      )::integer,
      0::integer
    into
      v_eligible_teams,
      v_missing_team_snapshots,
      v_invalid_rider_sizes,
      v_missing_start_numbers,
      v_invalid_captains,
      v_unexpected_rider_teams
    from per_participant_unit;
  else
    with eligible as (
      select distinct coalesce(e.participating_club_id,e.club_id) as team_id
      from public.race_team_entries e
      left join lateral (
        select p.status,p.startlist_status
        from public.race_preparations p
        where p.race_id=e.race_id
          and p.club_id=e.club_id
        order by p.updated_at desc nulls last,p.id desc
        limit 1
      ) latest_preparation on true
      where e.race_id=p_race_id
        and e.status in ('accepted','confirmed')
        and e.missed_startlist_at is null
        and coalesce(latest_preparation.status,'') <> 'missed_startlist'
        and coalesce(latest_preparation.startlist_status,'') <> 'missed_startlist'
        and coalesce(e.participating_club_id,e.club_id) is not null
    ),
    per_team as (
      select
        e.team_id,
        count(r.rider_id)::integer as rider_count,
        count(r.rider_id) filter (
          where public.race_role_is_captain_v1(r.role_snapshot)
        )::integer as captain_count,
        min(r.start_number) as first_team_start_number,
        min(r.start_number) filter (
          where public.race_role_is_captain_v1(r.role_snapshot)
        ) as captain_start_number,
        count(r.rider_id) filter (
          where r.start_number is null
        )::integer as missing_numbers
      from eligible e
      left join public.race_participant_riders r
        on r.race_id=p_race_id
       and r.team_id=e.team_id
      group by e.team_id
    ),
    counts as (
      select
        (select count(*)::integer from eligible) as eligible_teams,
        (
          select count(*)::integer
          from eligible e
          where not exists (
            select 1
            from public.race_participant_teams_v1 t
            where t.race_id=p_race_id
              and lower(coalesce(t.status,'accepted'))='accepted'
              and t.club_id=e.team_id
          )
        ) as missing_team_snapshots,
        (
          select count(*)::integer
          from per_team
          where rider_count < v_min_riders
             or rider_count > v_max_riders
        ) as invalid_rider_sizes,
        (
          select coalesce(sum(missing_numbers),0)::integer
          from per_team
        ) as missing_start_numbers,
        (
          select count(*)::integer
          from per_team
          where captain_count <> 1
             or captain_start_number is distinct from first_team_start_number
        ) as invalid_captains,
        (
          select count(distinct r.team_id)::integer
          from public.race_participant_riders r
          where r.race_id=p_race_id
            and not exists (
              select 1
              from eligible e
              where e.team_id=r.team_id
            )
        ) as unexpected_rider_teams
    )
    select
      eligible_teams,
      missing_team_snapshots,
      invalid_rider_sizes,
      missing_start_numbers,
      invalid_captains,
      unexpected_rider_teams
    into
      v_eligible_teams,
      v_missing_team_snapshots,
      v_invalid_rider_sizes,
      v_missing_start_numbers,
      v_invalid_captains,
      v_unexpected_rider_teams
    from counts;
  end if;

  -- Individual-only championship races use individual rider entries, not team announcements.
  -- Other race types retain the full team-announcement readiness gate.
  if v_individual_only then
    v_team_list_finalized := true;
  end if;

  v_ready :=
    v_team_list_finalized
    and v_current_game_at >= v_rider_deadline
    and v_pending_human_preparations = 0
    and v_eligible_teams >= v_min_teams
    and v_missing_team_snapshots = 0
    and v_invalid_rider_sizes = 0
    and v_missing_start_numbers = 0
    and v_invalid_captains = 0
    and v_unexpected_rider_teams = 0;

  v_reason := case
    when not v_team_list_finalized then 'team_list_not_finalized'
    when v_current_game_at < v_rider_deadline then 'rider_deadline_not_reached'
    when v_pending_human_preparations > 0 then 'registration_v2_human_preparation_pending'
    when v_eligible_teams < v_min_teams then 'insufficient_eligible_teams'
    when v_missing_team_snapshots > 0 then 'missing_participant_team_snapshots'
    when v_invalid_rider_sizes > 0 then 'invalid_team_rider_counts'
    when v_missing_start_numbers > 0 then 'missing_start_numbers'
    when v_invalid_captains > 0 then 'invalid_team_captains'
    when v_unexpected_rider_teams > 0 then 'unexpected_participant_rider_teams'
    else 'ready'
  end;

  return jsonb_build_object(
    'ready',v_ready,
    'reason',v_reason,
    'race_id',p_race_id,
    'individual_only',v_individual_only,
    'current_game_at',v_current_game_at,
    'rider_deadline_game_at',v_rider_deadline,
    'team_list_finalized',v_team_list_finalized,
    'minimum_teams',v_min_teams,
    'pending_human_preparations',v_pending_human_preparations,
    'eligible_teams',v_eligible_teams,
    'minimum_riders_per_team',v_min_riders,
    'maximum_riders_per_team',v_max_riders,
    'missing_participant_team_snapshots',v_missing_team_snapshots,
    'invalid_team_rider_counts',v_invalid_rider_sizes,
    'missing_start_numbers',v_missing_start_numbers,
    'invalid_team_captains',v_invalid_captains,
    'unexpected_participant_rider_teams',v_unexpected_rider_teams
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.race_startlist_engine_self_heal_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_readiness_before jsonb;
  v_readiness_after jsonb;
  v_team_list_repair jsonb := null;
  v_hierarchy_fill jsonb := null;
  v_startlist_repair jsonb := null;
  v_current_game_at timestamp without time zone;
  v_rider_deadline timestamp without time zone;
  v_team_list_attempted boolean := false;
  v_hierarchy_fill_attempted boolean := false;
  v_startlist_attempted boolean := false;
  v_team_list_error text := null;
  v_hierarchy_fill_error text := null;
  v_startlist_error text := null;
begin
  -- Never replace a manager's unfinalized plan with a repair-generated startlist.
  IF private.registration_v2_enabled(p_race_id)
     AND private.registration_v2_pending_human_preparations(p_race_id)>0 THEN
    RETURN jsonb_build_object('success',false,'ready',false,'reason','registration_v2_human_preparation_pending','race_id',p_race_id);
  END IF;
  if p_race_id is null then
    return jsonb_build_object(
      'ready',false,
      'reason','race_id_required',
      'readiness_before',jsonb_build_object('ready',false,'reason','race_id_required'),
      'readiness_after',jsonb_build_object('ready',false,'reason','race_id_required')
    );
  end if;

  v_current_game_at := public.get_current_game_timestamp()::timestamp without time zone;
  v_readiness_before := public.race_startlist_engine_readiness_v1(p_race_id);
  v_readiness_after := v_readiness_before;

  if coalesce((v_readiness_after->>'ready')::boolean,false) is not true
     and coalesce(v_readiness_after->>'reason','')='team_list_not_finalized'
  then
    v_team_list_attempted := true;
    begin
      v_team_list_repair := public.finalize_race_team_list_announcement_v1(p_race_id);
    exception when others then
      v_team_list_error := sqlstate || ': ' || sqlerrm;
    end;
    v_readiness_after := public.race_startlist_engine_readiness_v1(p_race_id);
  end if;

  begin
    v_rider_deadline :=
      nullif(v_readiness_after->>'rider_deadline_game_at','')::timestamp without time zone;
  exception when others then
    v_rider_deadline := null;
  end;

  /*
   * A short field is not an "unfillable-team" problem. Explicitly add teams
   * using the universal hierarchy before trying to finalize captains/numbers.
   */
  if coalesce((v_readiness_after->>'ready')::boolean,false) is not true
     and coalesce(v_readiness_after->>'reason','')='insufficient_eligible_teams'
     and (v_rider_deadline is null or v_current_game_at >= v_rider_deadline)
  then
    v_hierarchy_fill_attempted := true;
    begin
      v_hierarchy_fill := public.fill_race_ai_teams_v1(p_race_id);
    exception when others then
      v_hierarchy_fill_error := sqlstate || ': ' || sqlerrm;
    end;
    v_readiness_after := public.race_startlist_engine_readiness_v1(p_race_id);
  end if;

  /*
   * Once the rider deadline has passed, repair any remaining snapshots,
   * numbers, captain assignments or unfillable AI teams.
   */
  if coalesce((v_readiness_after->>'ready')::boolean,false) is not true
     and coalesce(v_readiness_after->>'reason','') not in (
       'rider_deadline_not_reached',
       'race_or_entry_rules_not_found',
       'race_id_required'
     )
     and (v_rider_deadline is null or v_current_game_at >= v_rider_deadline)
  then
    v_startlist_attempted := true;
    begin
      v_startlist_repair := public.finalize_race_startlist_captains_v1(p_race_id);
    exception when others then
      v_startlist_error := sqlstate || ': ' || sqlerrm;
    end;
    v_readiness_after := public.race_startlist_engine_readiness_v1(p_race_id);
  end if;

  return jsonb_build_object(
    'race_id',p_race_id,
    'ready',coalesce((v_readiness_after->>'ready')::boolean,false),
    'reason',coalesce(v_readiness_after->>'reason','unknown'),
    'current_game_at',v_current_game_at,
    'rider_deadline_game_at',v_rider_deadline,
    'readiness_before',v_readiness_before,
    'readiness_after',v_readiness_after,
    'team_list_repair_attempted',v_team_list_attempted,
    'team_list_repair_result',v_team_list_repair,
    'team_list_repair_error',v_team_list_error,
    'hierarchy_fill_attempted',v_hierarchy_fill_attempted,
    'hierarchy_fill_result',v_hierarchy_fill,
    'hierarchy_fill_error',v_hierarchy_fill_error,
    'startlist_repair_attempted',v_startlist_attempted,
    'startlist_repair_result',v_startlist_repair,
    'startlist_repair_error',v_startlist_error,
    'self_heal_model','team_shortage_hierarchy_v2'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.repair_race_startlist_consistency_v1(p_race_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_updated_existing int := 0;
  v_inserted_missing int := 0;
  v_updated_rider_names int := 0;
  v_updated_team_names int := 0;
  v_audit jsonb;
begin
  -- Never replace a manager's unfinalized plan with a repair-generated startlist.
  IF private.registration_v2_enabled(p_race_id)
     AND private.registration_v2_pending_human_preparations(p_race_id)>0 THEN
    RETURN jsonb_build_object('success',false,'ready',false,'reason','registration_v2_human_preparation_pending','race_id',p_race_id);
  END IF;
  -- Safe repair only:
  -- If a squad already exists in locked race_participant_riders,
  -- its race_team_entry may be restored/created as accepted.
  -- But accepted entries without participant riders are NOT auto-declined.

  with locked_squads as (
    select distinct
      rpr.race_id,
      rpr.team_id
    from public.race_participant_riders rpr
    where rpr.race_id = p_race_id
  ),
  upd as (
    update public.race_team_entries rte
    set
      status = 'accepted',
      participating_club_id = coalesce(rte.participating_club_id, rte.club_id),
      entry_source = coalesce(nullif(rte.entry_source, ''), 'repair_from_locked_startlist'),
      is_ai_filler = coalesce(rte.is_ai_filler, true),
      final_decision_at = coalesce(rte.final_decision_at, now()),
      updated_at = now()
    from locked_squads ls
    where rte.race_id = ls.race_id
      and (
        rte.club_id = ls.team_id
        or rte.participating_club_id = ls.team_id
      )
      and rte.status is distinct from 'accepted'
    returning 1
  )
  select count(*) into v_updated_existing
  from upd;

  with locked_squads as (
    select distinct
      rpr.race_id,
      rpr.team_id
    from public.race_participant_riders rpr
    where rpr.race_id = p_race_id
  ),
  ins as (
    insert into public.race_team_entries (
      race_id,
      club_id,
      participating_club_id,
      status,
      entry_source,
      is_ai_filler,
      final_decision_at
    )
    select
      ls.race_id,
      ls.team_id,
      ls.team_id,
      'accepted',
      'repair_from_locked_startlist',
      true,
      now()
    from locked_squads ls
    where not exists (
      select 1
      from public.race_team_entries rte
      where rte.race_id = ls.race_id
        and (
          rte.club_id = ls.team_id
          or rte.participating_club_id = ls.team_id
        )
    )
    returning 1
  )
  select count(*) into v_inserted_missing
  from ins;

  with upd as (
    update public.race_participant_riders rpr
    set rider_name_snapshot = trim(concat_ws(' ', r.first_name, r.last_name))
    from public.riders r
    where r.id = rpr.rider_id
      and rpr.race_id = p_race_id
      and nullif(trim(concat_ws(' ', r.first_name, r.last_name)), '') is not null
      and rpr.rider_name_snapshot is distinct from trim(concat_ws(' ', r.first_name, r.last_name))
    returning 1
  )
  select count(*) into v_updated_rider_names
  from upd;

  with upd as (
    update public.race_participant_riders rpr
    set team_name_snapshot = c.name
    from public.clubs c
    where c.id = rpr.team_id
      and rpr.race_id = p_race_id
      and nullif(trim(c.name), '') is not null
      and rpr.team_name_snapshot is distinct from c.name
    returning 1
  )
  select count(*) into v_updated_team_names
  from upd;

  v_audit := public.audit_race_startlist_consistency_v1(p_race_id);

  return jsonb_build_object(
    'race_id', p_race_id,
    'updated_existing_entries', v_updated_existing,
    'inserted_missing_entries', v_inserted_missing,
    'demoted_extra_accepted_entries', 0,
    'updated_rider_names', v_updated_rider_names,
    'updated_team_names', v_updated_team_names,
    'audit_after', v_audit
  );
end;
$function$;
COMMIT;
