-- PRIVATE REVIEW ONLY — do not execute in production without explicit approval.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '15s';
do $guard$
declare actual text;
begin
  select md5(replace(prosrc, E'\r\n', E'\n')) into actual
  from pg_proc
  where oid = 'public.race_engine_get_time_trial_rider_inputs_v1(uuid)'::regprocedure
    and provolatile = 's' and not prosecdef;
  if actual is distinct from 'a2c0e69c0195f9d34ca03043781c69fb' then
    raise exception 'TT tactic hotfix: existing function differs from reviewed version; stop and reconcile.';
  end if;
end
$guard$;
CREATE OR REPLACE FUNCTION public.race_engine_get_time_trial_rider_inputs_v1(p_stage_id uuid)
 RETURNS TABLE(race_id uuid, stage_id uuid, stage_format text, rider_id uuid, team_id uuid, rider_name text, team_name text, role_code text, stage_role text, stage_tactic text, time_trial smallint, flat smallint, climbing smallint, endurance smallint, resistance smallint, race_iq smallint, teamwork smallint, morale smallint, fatigue smallint, start_stamina numeric, fatigue_before_stage numeric, preparation_id uuid, stage_plan_id uuid, race_preparation_rider_id uuid, race_stage_plan_rider_id uuid, equipment_setup_id uuid, equipment_setup_source text, equipment_bonus_json jsonb, equipment_time_trial_bonus_pct numeric, equipment_fatigue_reduction_pct numeric, equipment_condition_factor numeric, race_support_bonus_pct numeric, fatigue_control_bonus_pct numeric, mechanical_reliability_bonus_pct numeric, command_effort_multiplier numeric, command_performance_modifier numeric, route_time_trial_weight numeric, route_flat_weight numeric, route_climbing_weight numeric, route_endurance_weight numeric, route_resistance_weight numeric, route_race_iq_weight numeric, route_teamwork_weight numeric, raw_time_trial_skill_score numeric, adjusted_time_trial_score numeric, predicted_time_seconds numeric, input_metadata_json jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with legacy_inputs as (
    select *
    from public.race_engine_get_time_trial_rider_inputs_v1_legacy_before_tt_tactics(
      p_stage_id
    )
  ),

  with_plan as (
    select
      legacy_inputs.*,

      coalesce(race_condition.race_sharpness, 50)::numeric
        as race_sharpness,

      greatest(
        -2.50,
        least(
          3.00,
          (coalesce(race_condition.race_sharpness, 50)::numeric - 50) * 0.06
        )
      )::numeric as race_sharpness_tt_start_stamina_modifier,

      greatest(
        -0.25,
        least(
          0.30,
          (coalesce(race_condition.race_sharpness, 50)::numeric - 50) * 0.008
        )
      )::numeric as race_sharpness_tt_score_modifier,

      greatest(
        0.986,
        least(
          1.010,
          1 - (
            (coalesce(race_condition.race_sharpness, 50)::numeric - 50)
            * 0.00035
          )
        )
      )::numeric as race_sharpness_tt_time_factor,

      greatest(
        0.985,
        least(
          1.010,
          1 - (
            (coalesce(race_condition.race_sharpness, 50)::numeric - 50)
            * 0.00030
          )
        )
      )::numeric as race_sharpness_tt_effort_factor,

      coalesce(
        selected_stage_plan.team_tactic_json,
        '{}'::jsonb
      ) as saved_team_tactic_json,

      coalesce(
        selected_stage_plan.rider_individual_tactics_json,
        '{}'::jsonb
      ) as saved_individual_tactics_json

    from legacy_inputs

    -- The legacy input already selects the correct plan for this preparation.
    -- A stage-level LIMIT 1 would mix plans across competing teams.
    left join public.race_stage_plans selected_stage_plan
      on selected_stage_plan.id = legacy_inputs.stage_plan_id
      and selected_stage_plan.race_preparation_id = legacy_inputs.preparation_id
      and (
        selected_stage_plan.stage_id = legacy_inputs.stage_id
        or selected_stage_plan.stage_id is null
      )

    left join public.rider_race_condition race_condition
      on race_condition.rider_id =
        legacy_inputs.rider_id
  ),

  normalized_plan as (
    select
      with_plan.*,

      public.normalize_time_trial_team_tactic_plan_v1(
        coalesce(
          with_plan.saved_team_tactic_json ->> 'tt_plan',
          with_plan.saved_team_tactic_json ->> 'tt_team_tactic_plan',
          with_plan.saved_team_tactic_json ->> 'plan',
          with_plan.stage_tactic,
          'tt_balanced_pace'
        )
      ) as normalized_tt_team_plan,

      coalesce(
        with_plan.saved_team_tactic_json
          #>> array[
            'tt_individual_tactics_by_rider',
            with_plan.rider_id::text,
            'before_split',
            'command'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'individual_tactics_by_rider',
            with_plan.rider_id::text,
            'before_split',
            'command'
          ],

        with_plan.saved_individual_tactics_json
          #>> array[
            with_plan.rider_id::text,
            'before_split',
            'command'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'tt_individual_tactics_by_rider',
            with_plan.rider_id::text,
            'before_split'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'individual_tactics_by_rider',
            with_plan.rider_id::text,
            'before_split'
          ],

        with_plan.saved_individual_tactics_json
          #>> array[
            with_plan.rider_id::text,
            'before_split'
          ],

        'follow_team_plan'
      ) as raw_before_split_command,

      coalesce(
        with_plan.saved_team_tactic_json
          #>> array[
            'tt_individual_tactics_by_rider',
            with_plan.rider_id::text,
            'after_split',
            'command'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'individual_tactics_by_rider',
            with_plan.rider_id::text,
            'after_split',
            'command'
          ],

        with_plan.saved_individual_tactics_json
          #>> array[
            with_plan.rider_id::text,
            'after_split',
            'command'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'tt_individual_tactics_by_rider',
            with_plan.rider_id::text,
            'after_split'
          ],

        with_plan.saved_team_tactic_json
          #>> array[
            'individual_tactics_by_rider',
            with_plan.rider_id::text,
            'after_split'
          ],

        with_plan.saved_individual_tactics_json
          #>> array[
            with_plan.rider_id::text,
            'after_split'
          ],

        'follow_team_plan'
      ) as raw_after_split_command

    from with_plan
  ),

  effect_rows as (
    select
      normalized_plan.*,

      effect.normalized_team_plan,
      effect.before_split_command,
      effect.after_split_command,
      effect.time_factor,
      effect.effort_multiplier,
      effect.performance_modifier,
      effect.blowup_risk_score

    from normalized_plan

    cross join lateral public.race_engine_tt_pacing_effect_v1(
      normalized_plan.normalized_tt_team_plan,
      normalized_plan.raw_before_split_command,
      normalized_plan.raw_after_split_command,
      normalized_plan.adjusted_time_trial_score,
      normalized_plan.fatigue_before_stage
    ) effect
  )

  select
    effect_rows.race_id,
    effect_rows.stage_id,
    effect_rows.stage_format,
    effect_rows.rider_id,
    effect_rows.team_id,
    effect_rows.rider_name,
    effect_rows.team_name,

    case
      when effect_rows.stage_format = 'team_time_trial'
        then 'team_time_trial_rider'
      when effect_rows.stage_format in (
        'prologue',
        'individual_time_trial'
      )
        then 'time_trial_rider'
      else effect_rows.role_code
    end as role_code,

    case
      when effect_rows.stage_format = 'team_time_trial'
        then 'team_time_trial_rider'
      when effect_rows.stage_format in (
        'prologue',
        'individual_time_trial'
      )
        then 'time_trial_rider'
      else effect_rows.stage_role
    end as stage_role,

    effect_rows.normalized_team_plan
      as stage_tactic,

    effect_rows.time_trial,
    effect_rows.flat,
    effect_rows.climbing,
    effect_rows.endurance,
    effect_rows.resistance,
    effect_rows.race_iq,
    effect_rows.teamwork,
    effect_rows.morale,
    effect_rows.fatigue,
    greatest(
      1,
      least(
        100,
        coalesce(effect_rows.start_stamina, 100)
        + coalesce(effect_rows.race_sharpness_tt_start_stamina_modifier, 0)
      )
    )::numeric as start_stamina,

    effect_rows.fatigue_before_stage,
    effect_rows.preparation_id,
    effect_rows.stage_plan_id,
    effect_rows.race_preparation_rider_id,
    effect_rows.race_stage_plan_rider_id,
    effect_rows.equipment_setup_id,
    effect_rows.equipment_setup_source,
    effect_rows.equipment_bonus_json,
    effect_rows.equipment_time_trial_bonus_pct,
    effect_rows.equipment_fatigue_reduction_pct,
    effect_rows.equipment_condition_factor,
    effect_rows.race_support_bonus_pct,
    effect_rows.fatigue_control_bonus_pct,
    effect_rows.mechanical_reliability_bonus_pct,

    greatest(
      0.75,
      least(
        1.50,
        coalesce(effect_rows.command_effort_multiplier, 1)
        * effect_rows.effort_multiplier
        * coalesce(effect_rows.race_sharpness_tt_effort_factor, 1)
      )
    )::numeric as command_effort_multiplier,

    greatest(
      -0.10,
      least(
        0.10,
        coalesce(effect_rows.command_performance_modifier, 0)
        + effect_rows.performance_modifier
      )
    )::numeric as command_performance_modifier,

    effect_rows.route_time_trial_weight,
    effect_rows.route_flat_weight,
    effect_rows.route_climbing_weight,
    effect_rows.route_endurance_weight,
    effect_rows.route_resistance_weight,
    effect_rows.route_race_iq_weight,
    effect_rows.route_teamwork_weight,
    effect_rows.raw_time_trial_skill_score,

    greatest(
      1,
      least(
        99,
        coalesce(effect_rows.adjusted_time_trial_score, 50)
        + (
            effect_rows.performance_modifier
            * 100
          )
        + coalesce(effect_rows.race_sharpness_tt_score_modifier, 0)
      )
    )::numeric as adjusted_time_trial_score,

    greatest(
      60,
      round(
        coalesce(effect_rows.predicted_time_seconds, 60)
        * effect_rows.time_factor
        * coalesce(effect_rows.race_sharpness_tt_time_factor, 1)
      )
    )::numeric as predicted_time_seconds,

    coalesce(
      effect_rows.input_metadata_json,
      '{}'::jsonb
    )
    || jsonb_build_object(
      'tt_stage_plan_tactics_applied',
        true,

      'tt_stage_plan_engine_version',
        '2026-06-18-v1',

      'tt_plan',
        effect_rows.normalized_team_plan,

      'tt_team_tactic_plan',
        effect_rows.normalized_team_plan,

      'before_split',
        effect_rows.before_split_command,

      'after_split',
        effect_rows.after_split_command,

      'tt_time_factor',
        effect_rows.time_factor,

      'tt_effort_multiplier',
        effect_rows.effort_multiplier,

      'tt_performance_modifier',
        effect_rows.performance_modifier,

      'tt_blowup_risk_score',
        effect_rows.blowup_risk_score,

      'tt_native_engine_input_wrapper',
        'race_engine_get_time_trial_rider_inputs_v1',

      'race_sharpness_engine_applied',
        true,

      'race_sharpness_engine_version',
        '2026-06-19-phase-3c',

      'race_sharpness',
        effect_rows.race_sharpness,

      'race_sharpness_tt_start_stamina_modifier',
        effect_rows.race_sharpness_tt_start_stamina_modifier,

      'race_sharpness_tt_score_modifier',
        effect_rows.race_sharpness_tt_score_modifier,

      'race_sharpness_tt_time_factor',
        effect_rows.race_sharpness_tt_time_factor,

      'race_sharpness_tt_effort_factor',
        effect_rows.race_sharpness_tt_effort_factor
    ) as input_metadata_json

  from effect_rows;
$function$;

do $guard$
declare actual text;
begin
  select md5(replace(prosrc, E'\r\n', E'\n')) into actual
  from pg_proc
  where oid = 'public.race_engine_get_time_trial_rider_inputs_v1(uuid)'::regprocedure
    and provolatile = 's' and not prosecdef;
  if actual is distinct from '7d04b3dc3fc054a70f9690cac3655efe' then
    raise exception 'TT tactic hotfix: existing function differs from reviewed version; stop and reconcile.';
  end if;
end
$guard$;
COMMIT;
