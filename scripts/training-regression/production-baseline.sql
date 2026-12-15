-- Sanitized function definitions from read-only production catalog inspection, 2026-12-15. No rider data.
set check_function_bodies = off;
CREATE OR REPLACE FUNCTION public.apply_focus_progress(p_rider_id uuid, p_focus_code text, p_total_value numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_total_value is null or p_total_value <= 0 then
    return;
  end if;

  case coalesce(p_focus_code, 'general')
    when 'sprint' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',      p_total_value * 0.40);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',        p_total_value * 0.15);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',   p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance',  p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',    p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial',  p_total_value * 0.06);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    p_total_value * 0.03);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',     p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',    p_total_value * 0.05);

    when 'climbing' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    p_total_value * 0.40);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',   p_total_value * 0.16);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',    p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance',  p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',        p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',      p_total_value * 0.03);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial',  p_total_value * 0.06);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',     p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',    p_total_value * 0.05);

    when 'flat' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',        p_total_value * 0.28);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',      p_total_value * 0.18);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',   p_total_value * 0.14);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance',  p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',    p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial',  p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',     p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',    p_total_value * 0.05);

    when 'time_trial' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial',  p_total_value * 0.34);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',   p_total_value * 0.18);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance',  p_total_value * 0.12);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',    p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',        p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',      p_total_value * 0.06);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',     p_total_value * 0.06);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',    p_total_value * 0.04);

    else
      -- General training/camp: full value split equally across all 9 skills.
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',      p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial',  p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',   p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',        p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',    p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance',  p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',     p_total_value * (1.0 / 9.0));
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',    p_total_value * (1.0 / 9.0));
  end case;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_daily_coach_regular_training_v1(p_processed_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current_game_date date;
  v_processed_date date;

  r record;

  v_focus_code text;
  v_resolved_intensity text;

  v_activity_type text;
  v_fatigue_load integer;
  v_recovery_bonus integer;
  v_development_value_base numeric;
  v_development_eligible boolean;

  v_weather_state text;
  v_weather_modifier numeric;

  v_availability_modifier numeric;
  v_rider_age integer;

  v_has_blocking_case boolean;
  v_has_training_camp boolean;
  v_has_race_commitment boolean;
  v_manager_is_valid boolean;

  v_coach_training_multiplier numeric := 1.0;
  v_coach_development_multiplier numeric := 1.0;
  v_coach_youth_multiplier numeric := 1.0;

  v_final_development_value numeric := 0;

  v_inserted_rows integer := 0;
  v_consumed_rows integer := 0;
  v_skipped_rows integer := 0;
  v_superseded_rows integer := 0;
  v_row_count integer;
begin
  v_current_game_date :=
    public.get_current_game_date_date();

  if v_current_game_date is null then
    raise exception
      'process_daily_coach_regular_training_v1: could not resolve current game date';
  end if;

  v_processed_date :=
    coalesce(
      p_processed_date,
      (v_current_game_date - interval '1 day')::date
    );

  for r in
    select
      p.id as daily_plan_id,
      p.club_id,
      p.rider_id,
      p.plan_date,
      p.focus_code,
      p.intensity,
      p.source_type,
      p.source_staff_id,
      p.decision_quality_score,
      p.coach_availability_factor,
      p.fatigue_snapshot,
      p.projected_fatigue_after,
      p.decision_reason_json,

      rd.birth_date,
      coalesce(
        rd.availability_status,
        'fit'
      ) as availability_status,

      c.country_code,

      case
        when coalesce(c.club_type, 'main') = 'developing'
          then 'u23'
        else 'first_team'
      end as team_scope,

      coalesce(
        m.management_mode,
        'inherit'
      ) as management_mode

    from public.rider_regular_training_daily_plans p

    join public.club_riders cr
      on cr.club_id = p.club_id
     and cr.rider_id = p.rider_id

    join public.riders rd
      on rd.id = p.rider_id

    join public.clubs c
      on c.id = p.club_id
     and c.deleted_at is null

    left join public.rider_regular_training_management m
      on m.club_id = p.club_id
     and m.rider_id = p.rider_id

    where p.plan_date = v_processed_date
      and p.status = 'planned'
      and p.source_type in (
        'head_coach',
        'u23_head_coach',
        'manual_override'
      )

    order by
      p.club_id,
      p.rider_id
  loop
    -- A permanent Manual rider must not consume an old automatic forecast.
    if r.source_type in (
         'head_coach',
         'u23_head_coach'
       )
       and r.management_mode = 'manual' then

      update public.rider_regular_training_daily_plans
      set
        status = 'superseded',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'superseded',
            'consumption_reason',
              'rider_is_manually_managed',
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_superseded_rows :=
        v_superseded_rows + 1;

      continue;
    end if;

    -- Automatic plans are valid only while the same automation owner remains
    -- enabled. A manual one-day override remains valid independently.
    if r.source_type in (
         'head_coach',
         'u23_head_coach'
       ) then

      select exists (
        select 1
        from public.club_regular_training_automation a
        where a.club_id = r.club_id
          and a.is_enabled = true
          and a.manager_role = r.source_type
          and a.manager_staff_id = r.source_staff_id
      )
      into v_manager_is_valid;

      if not v_manager_is_valid then
        update public.rider_regular_training_daily_plans
        set
          status = 'superseded',
          decision_reason_json =
            coalesce(
              decision_reason_json,
              '{}'::jsonb
            )
            || jsonb_build_object(
              'consumption_status',
                'superseded',
              'consumption_reason',
                'automation_owner_changed_or_disabled',
              'consumption_checked_at',
                now()
            ),
          updated_at = now()
        where id = r.daily_plan_id;

        v_superseded_rows :=
          v_superseded_rows + 1;

        continue;
      end if;
    end if;

    -- Another processor (race, camp, etc.) always has priority.
    if exists (
      select 1
      from public.rider_daily_activity a
      where a.rider_id = r.rider_id
        and a.activity_date = v_processed_date
    ) then
      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              'daily_activity_already_exists',
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;

      continue;
    end if;

    -- Re-check live health/availability at consumption time.
    if r.availability_status in (
         'injured',
         'sick'
       ) then
      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              'rider_unavailable_at_consumption',
            'availability_status',
              r.availability_status,
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;

      continue;
    end if;

    select exists (
      select 1
      from public.rider_health_cases hc
      where hc.rider_id = r.rider_id
        and hc.status in (
          'active',
          'recovering'
        )
        and hc.training_blocked = true
    )
    into v_has_blocking_case;

    if v_has_blocking_case then
      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              'health_case_blocks_training',
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;

      continue;
    end if;

    -- Defensive race/camp check in addition to the activity-table priority.
    select exists (
      select 1
      from public.training_camp_participants tcp
      join public.training_camp_bookings tcb
        on tcb.id = tcp.booking_id
      where tcp.rider_id = r.rider_id
        and tcb.status in (
          'planned',
          'active'
        )
        and v_processed_date between
          tcb.start_date
          and tcb.end_date
    )
    into v_has_training_camp;

    select exists (
      select 1
      from public.race_preparation_riders rpr
      join public.race_preparations rp
        on rp.id = rpr.race_preparation_id
      join public.races rr
        on rr.id = rp.race_id
      where rpr.rider_id = r.rider_id
        and rp.participating_club_id = r.club_id
        and rp.status in (
          'submitted',
          'locked'
        )
        and v_processed_date between
          rr.start_date
          and rr.end_date
        and exists (
          select 1
          from public.race_stages rs
          where rs.race_id = rr.id
            and rs.stage_date = v_processed_date
            and coalesce(
              rs.weather_cancelled,
              false
            ) = false
        )
    )
    into v_has_race_commitment;

    if v_has_training_camp
       or v_has_race_commitment then

      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              case
                when v_has_training_camp
                  then 'training_camp_controls_activity'
                else 'race_day_controls_activity'
              end,
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;

      continue;
    end if;

    v_focus_code :=
      r.focus_code;

    v_resolved_intensity :=
      r.intensity;

    if v_focus_code is null
       or v_resolved_intensity is null then

      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              'plan_values_missing',
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;

      continue;
    end if;

    -- Exact production regular-training activity rules.
    v_activity_type := 'training';
    v_development_eligible := true;
    v_recovery_bonus := 0;

    if v_focus_code = 'day_off' then
      v_activity_type := 'recovery';
      v_development_eligible := false;
      v_resolved_intensity := 'normal';

    elsif v_focus_code = 'recovery' then
      v_activity_type := 'recovery';
      v_development_eligible := false;
    end if;

    if v_resolved_intensity = 'hard'
       and r.availability_status = 'not_fully_fit' then
      v_resolved_intensity := 'normal';
    end if;

    if v_focus_code = 'recovery'
       and v_resolved_intensity = 'hard' then
      v_resolved_intensity := 'normal';
    end if;

    if v_focus_code = 'day_off' then
      v_fatigue_load := 0;
      v_recovery_bonus := 3;
      v_development_value_base := 0;

    elsif v_activity_type = 'recovery' then
      if v_resolved_intensity in (
           'light',
           'normal'
         ) then
        v_fatigue_load := 0;
        v_recovery_bonus := 2;
        v_development_value_base := 0;
      else
        v_fatigue_load := 0;
        v_recovery_bonus := 0;
        v_development_value_base := 0;
      end if;

    else
      if v_resolved_intensity = 'light' then
        v_fatigue_load := 6;
        v_development_value_base := 0.006;

      elsif v_resolved_intensity = 'normal' then
        v_fatigue_load := 10;
        v_development_value_base := 0.012;

      else
        v_fatigue_load := 14;
        v_development_value_base := 0.018;
      end if;
    end if;

    begin
      select
        ws.weather_state,
        ws.weather_modifier
      into
        v_weather_state,
        v_weather_modifier
      from public.get_regular_training_weather_state(
        r.country_code,
        v_processed_date
      ) ws
      limit 1;

    exception
      when others then
        v_weather_state := 'normal';
        v_weather_modifier := 1.0;
    end;

    v_weather_state :=
      coalesce(
        v_weather_state,
        'normal'
      );

    v_weather_modifier :=
      coalesce(
        v_weather_modifier,
        1.0
      );

    v_availability_modifier :=
      case
        when r.availability_status = 'fit'
          then 1.00
        when r.availability_status = 'not_fully_fit'
          then 0.80
        else 0.00
      end;

    v_coach_training_multiplier := 1.0;
    v_coach_development_multiplier := 1.0;
    v_coach_youth_multiplier := 1.0;

    select
      training_efficiency_multiplier,
      development_multiplier,
      youth_dev_multiplier
    into
      v_coach_training_multiplier,
      v_coach_development_multiplier,
      v_coach_youth_multiplier
    from public.get_head_coach_effects(
      r.club_id
    );

    if r.birth_date is not null then
      v_rider_age :=
        extract(
          year from age(
            v_processed_date,
            r.birth_date
          )
        )::integer;
    else
      v_rider_age := 0;
    end if;

    v_final_development_value :=
      v_development_value_base
      * coalesce(
          v_weather_modifier,
          1.0
        )
      * coalesce(
          v_availability_modifier,
          1.0
        )
      * coalesce(
          v_coach_training_multiplier,
          1.0
        )
      * coalesce(
          v_coach_development_multiplier,
          1.0
        );

    if v_rider_age > 0
       and v_rider_age <= 23 then
      v_final_development_value :=
        v_final_development_value
        * coalesce(
            v_coach_youth_multiplier,
            1.0
          );
    end if;

    insert into public.rider_daily_activity (
      rider_id,
      activity_date,
      participated,
      source,
      activity_type,
      intensity,
      fatigue_load,
      recovery_bonus,
      metadata
    )
    values (
      r.rider_id,
      v_processed_date,
      case
        when v_focus_code = 'day_off'
          then false
        else true
      end,
      'regular_training',
      v_activity_type,
      v_resolved_intensity,
      v_fatigue_load,
      v_recovery_bonus,
      jsonb_build_object(
        'training_system',
          'regular_training',

        'focus_code',
          v_focus_code,

        'regular_training_display_label',
          case
            when v_focus_code = 'day_off'
              then 'Day Off'
            else v_focus_code
          end,

        'is_day_off',
          v_focus_code = 'day_off',

        'resolved_intensity',
          case
            when v_focus_code = 'day_off'
              then null
            else v_resolved_intensity
          end,

        'weather_state',
          v_weather_state,

        'weather_modifier',
          v_weather_modifier,

        'availability_modifier',
          v_availability_modifier,

        'development_value_base',
          v_final_development_value,

        'used_rider_plan',
          false,

        'used_club_default',
          false,

        'used_head_coach_daily_plan',
          r.source_type in (
            'head_coach',
            'u23_head_coach'
          ),

        'used_manual_daily_override',
          r.source_type = 'manual_override',

        'daily_plan_id',
          r.daily_plan_id,

        'daily_plan_source_type',
          r.source_type,

        'daily_plan_source_staff_id',
          r.source_staff_id,

        'decision_quality_score',
          r.decision_quality_score,

        'coach_availability_factor',
          r.coach_availability_factor,

        'fatigue_snapshot',
          r.fatigue_snapshot,

        'projected_fatigue_after',
          r.projected_fatigue_after,

        'decision_reason',
          coalesce(
            r.decision_reason_json,
            '{}'::jsonb
          ),

        'development_eligible',
          v_development_eligible,

        'coach_training_multiplier',
          coalesce(
            v_coach_training_multiplier,
            1.0
          ),

        'coach_development_multiplier',
          coalesce(
            v_coach_development_multiplier,
            1.0
          ),

        'coach_youth_multiplier',
          case
            when v_rider_age > 0
             and v_rider_age <= 23
              then coalesce(
                v_coach_youth_multiplier,
                1.0
              )
            else 1.0
          end,

        'staff_training_modifier_applied',
          case
            when v_focus_code = 'day_off'
              then false
            else true
          end,

        'team_scope',
          r.team_scope,

        'processor_version',
          'head_coach_daily_plan_consumer_v1'
      )
    )
    on conflict do nothing;

    get diagnostics
      v_row_count = row_count;

    if v_row_count = 1 then
      update public.rider_regular_training_daily_plans
      set
        status = 'consumed',
        consumed_at = now(),
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'consumed',
            'consumption_processor',
              'process_daily_coach_regular_training_v1',
            'consumed_activity_date',
              v_processed_date,
            'consumed_at',
              now(),
            'applied_focus_code',
              v_focus_code,
            'applied_intensity',
              v_resolved_intensity,
            'applied_fatigue_load',
              v_fatigue_load,
            'applied_recovery_bonus',
              v_recovery_bonus,
            'applied_development_value',
              v_final_development_value
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_inserted_rows :=
        v_inserted_rows + 1;

      v_consumed_rows :=
        v_consumed_rows + 1;

    else
      update public.rider_regular_training_daily_plans
      set
        status = 'skipped',
        decision_reason_json =
          coalesce(
            decision_reason_json,
            '{}'::jsonb
          )
          || jsonb_build_object(
            'consumption_status',
              'skipped',
            'consumption_reason',
              'activity_insert_conflict',
            'consumption_checked_at',
              now()
          ),
        updated_at = now()
      where id = r.daily_plan_id;

      v_skipped_rows :=
        v_skipped_rows + 1;
    end if;
  end loop;

  return jsonb_build_object(
    'ok',
      true,
    'version',
      'head_coach_daily_plan_consumer_v1',
    'processed_date',
      v_processed_date,
    'inserted_activity_rows',
      v_inserted_rows,
    'consumed_plan_rows',
      v_consumed_rows,
    'skipped_plan_rows',
      v_skipped_rows,
    'superseded_plan_rows',
      v_superseded_rows
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_daily_regular_training_base_head_coach_v1()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$declare
  v_current_game_date date;
  v_processed_date date;
  v_iso_dow integer;

  r record;

  v_birth_date date;
  v_club_id uuid;
  v_country_code text;
  v_team_scope text;

  v_focus_code text;
  v_resolved_intensity text;
  v_auto_when_free boolean;
  v_preferred_days integer[];

  v_used_rider_plan boolean;
  v_used_club_default boolean;

  v_activity_type text;
  v_fatigue_load integer;
  v_recovery_bonus integer;
  v_development_value_base numeric;
  v_development_eligible boolean;

  v_weather_state text;
  v_weather_modifier numeric;

  v_availability_modifier numeric;
  v_rider_age integer;

  v_has_blocking_case boolean;

  v_coach_training_multiplier numeric := 1.0;
  v_coach_development_multiplier numeric := 1.0;
  v_coach_youth_multiplier numeric := 1.0;

  v_final_development_value numeric := 0;
begin
  v_current_game_date := public.get_current_game_date_date();

  if v_current_game_date is null then
    raise exception 'process_daily_regular_training: could not resolve current game date';
  end if;

  v_processed_date := (v_current_game_date - interval '1 day')::date;
  v_iso_dow := extract(isodow from v_processed_date)::int;

  for r in
    with rider_base as (
      select
        rd.id as rider_id,
        rd.birth_date,
        coalesce(rd.availability_status, 'fit') as availability_status,
        cr.club_id,
        c.country_code,
        case
          when coalesce(c.club_type, 'main') = 'developing' then 'u23'
          else 'first_team'
        end as team_scope
      from public.riders rd
      join public.club_riders cr
        on cr.rider_id = rd.id
      join public.clubs c
        on c.id = cr.club_id
      where c.deleted_at is null
    )
    select
      rb.rider_id,
      rb.birth_date,
      rb.availability_status,
      rb.club_id,
      rb.country_code,
      rb.team_scope,

      rp.focus_code as rider_plan_focus_code,
      rp.intensity as rider_plan_intensity,
      rp.auto_when_free as rider_plan_auto_when_free,
      rp.preferred_days as rider_plan_preferred_days,

      cd.focus_code as default_focus_code,
      cd.intensity as default_intensity,
      cd.auto_when_free as default_auto_when_free
    from rider_base rb
    left join lateral (
      select
        p.focus_code,
        p.intensity,
        p.auto_when_free,
        p.preferred_days
      from public.rider_regular_training_plans p
      where p.rider_id = rb.rider_id
        and p.club_id = rb.club_id
        and coalesce(p.is_active, true) = true
      order by p.updated_at desc nulls last, p.created_at desc nulls last
      limit 1
    ) rp on true
    left join lateral (
      select
        d.focus_code,
        d.intensity,
        d.auto_when_free
      from public.club_regular_training_defaults d
      where d.club_id = rb.club_id
        and d.team_scope in (rb.team_scope, 'all')
      order by
        case
          when d.team_scope = rb.team_scope then 0
          when d.team_scope = 'all' then 1
          else 2
        end,
        d.updated_at desc nulls last,
        d.created_at desc nulls last
      limit 1
    ) cd on true
  loop
    if exists (
      select 1
      from public.rider_daily_activity a
      where a.rider_id = r.rider_id
        and a.activity_date = v_processed_date
    ) then
      continue;
    end if;

    v_birth_date := r.birth_date;
    v_club_id := r.club_id;
    v_country_code := r.country_code;
    v_team_scope := r.team_scope;

    v_focus_code := coalesce(r.rider_plan_focus_code, r.default_focus_code);
    v_resolved_intensity := coalesce(r.rider_plan_intensity, r.default_intensity);
    v_auto_when_free := coalesce(r.rider_plan_auto_when_free, r.default_auto_when_free, false);

    v_used_rider_plan := r.rider_plan_focus_code is not null;
    v_used_club_default := r.rider_plan_focus_code is null and r.default_focus_code is not null;

    if v_focus_code is null or v_resolved_intensity is null then
      continue;
    end if;

    if coalesce(v_auto_when_free, false) = false then
      continue;
    end if;

    v_preferred_days := r.rider_plan_preferred_days;

    if v_preferred_days is not null and array_length(v_preferred_days, 1) is not null then
      if not (v_iso_dow = any(v_preferred_days)) then
        continue;
      end if;
    end if;

    if r.availability_status in ('injured', 'sick') then
      continue;
    end if;

    select exists (
      select 1
      from public.rider_health_cases hc
      where hc.rider_id = r.rider_id
        and hc.status in ('active', 'recovering')
        and hc.training_blocked = true
    )
    into v_has_blocking_case;

    if v_has_blocking_case then
      continue;
    end if;

    v_activity_type := 'training';
    v_development_eligible := true;
    v_recovery_bonus := 0;

    if v_focus_code = 'day_off' then
      -- Day off is intentionally not training.
      -- Store it as recovery-type activity to avoid needing a new activity_type constraint.
      v_activity_type := 'recovery';
      v_development_eligible := false;
      v_resolved_intensity := 'normal';
    elsif v_focus_code = 'recovery' then
      v_activity_type := 'recovery';
      v_development_eligible := false;
    end if;

    if v_resolved_intensity = 'hard' and r.availability_status = 'not_fully_fit' then
      v_resolved_intensity := 'normal';
    end if;

    if v_focus_code = 'recovery' and v_resolved_intensity = 'hard' then
      v_resolved_intensity := 'normal';
    end if;

    if v_focus_code = 'day_off' then
      -- Full rest day:
      -- no skill gain, no fatigue load, stronger recovery support.
      v_fatigue_load := 0;
      v_recovery_bonus := 3;
      v_development_value_base := 0;

    elsif v_activity_type = 'recovery' then
      if v_resolved_intensity = 'light' then
        v_fatigue_load := 0;
        v_recovery_bonus := 2;
        v_development_value_base := 0;
      elsif v_resolved_intensity = 'normal' then
        v_fatigue_load := 0;
        v_recovery_bonus := 2;
        v_development_value_base := 0;
      else
        v_fatigue_load := 0;
        v_recovery_bonus := 0;
        v_development_value_base := 0;
      end if;

    else
      if v_resolved_intensity = 'light' then
        v_fatigue_load := 6;
        v_development_value_base := 0.006;
      elsif v_resolved_intensity = 'normal' then
        v_fatigue_load := 10;
        v_development_value_base := 0.012;
      else
        v_fatigue_load := 14;
        v_development_value_base := 0.018;
      end if;
    end if;

    begin
      select
        ws.weather_state,
        ws.weather_modifier
      into
        v_weather_state,
        v_weather_modifier
      from public.get_regular_training_weather_state(v_country_code, v_processed_date) ws
      limit 1;
    exception
      when others then
        v_weather_state := 'normal';
        v_weather_modifier := 1.0;
    end;

    v_weather_state := coalesce(v_weather_state, 'normal');
    v_weather_modifier := coalesce(v_weather_modifier, 1.0);

    v_availability_modifier :=
      case
        when r.availability_status = 'fit' then 1.00
        when r.availability_status = 'not_fully_fit' then 0.80
        else 0.00
      end;

    v_coach_training_multiplier := 1.0;
    v_coach_development_multiplier := 1.0;
    v_coach_youth_multiplier := 1.0;

    if v_club_id is not null then
      select
        training_efficiency_multiplier,
        development_multiplier,
        youth_dev_multiplier
      into
        v_coach_training_multiplier,
        v_coach_development_multiplier,
        v_coach_youth_multiplier
      from public.get_head_coach_effects(v_club_id);
    end if;

    if v_birth_date is not null then
      v_rider_age := extract(year from age(v_processed_date, v_birth_date))::int;
    else
      v_rider_age := 0;
    end if;

    v_final_development_value :=
      v_development_value_base
      * coalesce(v_weather_modifier, 1.0)
      * coalesce(v_availability_modifier, 1.0)
      * coalesce(v_coach_training_multiplier, 1.0)
      * coalesce(v_coach_development_multiplier, 1.0);

    if v_rider_age > 0 and v_rider_age <= 23 then
      v_final_development_value :=
        v_final_development_value
        * coalesce(v_coach_youth_multiplier, 1.0);
    end if;

    insert into public.rider_daily_activity (
      rider_id,
      activity_date,
      participated,
      source,
      activity_type,
      intensity,
      fatigue_load,
      recovery_bonus,
      metadata
    )
    values (
      r.rider_id,
      v_processed_date,
      case when v_focus_code = 'day_off' then false else true end,
      'regular_training',
      v_activity_type,
      v_resolved_intensity,
      v_fatigue_load,
      v_recovery_bonus,
      jsonb_build_object(
        'training_system', 'regular_training',
        'focus_code', v_focus_code,
        'regular_training_display_label',
          case
            when v_focus_code = 'day_off' then 'Day Off'
            else v_focus_code
          end,
        'is_day_off', v_focus_code = 'day_off',
        'resolved_intensity',
          case
            when v_focus_code = 'day_off' then null
            else v_resolved_intensity
          end,
        'weather_state', v_weather_state,
        'weather_modifier', v_weather_modifier,
        'availability_modifier', v_availability_modifier,
        'development_value_base', v_final_development_value,
        'used_rider_plan', v_used_rider_plan,
        'used_club_default', v_used_club_default,
        'development_eligible', v_development_eligible,
        'coach_training_multiplier', coalesce(v_coach_training_multiplier, 1.0),
        'coach_development_multiplier', coalesce(v_coach_development_multiplier, 1.0),
        'coach_youth_multiplier',
          case
            when v_rider_age > 0 and v_rider_age <= 23 then coalesce(v_coach_youth_multiplier, 1.0)
            else 1.0
          end,
        'staff_training_modifier_applied',
          case when v_focus_code = 'day_off' then false else true end,
        'team_scope', v_team_scope
      )
    )
    on conflict do nothing;
  end loop;

  return;
end;$function$;
CREATE OR REPLACE FUNCTION public.process_daily_fatigue()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current_game_date date;
  v_processed_date date;

  r record;

  v_club_id uuid;

  v_explicit_load integer;
  v_implicit_legacy_load integer;
  v_total_load integer;
  v_fatigue_load_to_apply integer;
  v_total_recovery_bonus integer;
  v_travel_fatigue_delta integer;

  v_had_heavy_load boolean;
  v_consecutive_heavy_days integer;
  v_consecutive_heavy_bonus integer;

  v_age_years integer;
  v_rested boolean;
  v_training_camp_today boolean;
  v_daily_recovery integer;

  v_new_fatigue integer;
  v_overload_score numeric;

  v_outcome text;
  v_roll numeric;
  v_downtime_roll numeric;
  v_recovery_modifier integer;

  v_open_case_id uuid;
  v_open_case_status text;

  v_case_code text;
  v_severity text;
  v_active_days integer;
  v_recovery_days integer;
  v_fatigue_floor integer;

  v_legacy_status text;

  v_coach_overload_risk_multiplier numeric := 1.0;
  v_doctor_risk_multiplier numeric := 1.0;
  v_doctor_recovery_duration_multiplier numeric := 1.0;
  v_doctor_daily_recovery_bonus integer := 0;
  v_doctor_fatigue_floor_reduction integer := 0;
begin
  v_current_game_date := public.get_current_game_date_date();

  if v_current_game_date is null then
    raise exception 'process_daily_fatigue: could not resolve current game date';
  end if;

  v_processed_date := (v_current_game_date - interval '1 day')::date;

  for r in
    select
      rd.id,
      rd.birth_date,
      coalesce(rd.fatigue, 0) as fatigue,
      rd.fatigue_updated_on,
      coalesce(rd.consecutive_heavy_days, 0) as consecutive_heavy_days,
      rd.unavailable_until,
      rd.unavailable_reason,
      coalesce(rd.recovery, 50) as recovery_stat,
      coalesce(rd.resistance, 50) as resistance_stat,
      coalesce(rd.morale, 50) as morale_value,
      coalesce(rd.availability_status, 'fit') as availability_status,

      club_link.club_id,

      a.participated,
      a.source as activity_source,
      a.source_id as activity_source_id,
      a.activity_type,
      a.intensity,
      coalesce(a.fatigue_load, 0) as fatigue_load,
      coalesce(a.recovery_bonus, 0) as recovery_bonus,
      coalesce(travel.travel_fatigue_delta, 0) as travel_fatigue_delta,

      case
        when a.source = 'race' and a.source_id is not null then exists (
          select 1
          from public.race_stage_authoritative_runs authority
          join public.race_stage_rider_states rider_state
            on rider_state.simulation_run_id = authority.simulation_run_id
           and rider_state.rider_id = rd.id
           and rider_state.stage_status in ('finished', 'dnf', 'otl')
          where authority.stage_id = a.source_id
        )
        else false
      end as authoritative_race_fatigue_applied
    from public.riders rd
    left join lateral (
      select cr.club_id
      from public.club_riders cr
      where cr.rider_id = rd.id
      limit 1
    ) as club_link on true
    left join public.rider_daily_activity a
      on a.rider_id = rd.id
     and a.activity_date = v_processed_date
    left join public.get_rider_travel_fatigue_impacts_for_date_v1(v_processed_date) travel
      on travel.rider_id = rd.id
  loop
    if r.fatigue_updated_on = v_processed_date then
      continue;
    end if;

    v_club_id := r.club_id;

    v_coach_overload_risk_multiplier := 1.0;
    v_doctor_risk_multiplier := 1.0;
    v_doctor_recovery_duration_multiplier := 1.0;
    v_doctor_daily_recovery_bonus := 0;
    v_doctor_fatigue_floor_reduction := 0;

    if v_club_id is not null then
      select overload_risk_multiplier
      into v_coach_overload_risk_multiplier
      from public.get_head_coach_effects(v_club_id);

      select
        risk_multiplier,
        recovery_duration_multiplier,
        daily_recovery_bonus,
        fatigue_floor_reduction
      into
        v_doctor_risk_multiplier,
        v_doctor_recovery_duration_multiplier,
        v_doctor_daily_recovery_bonus,
        v_doctor_fatigue_floor_reduction
      from public.get_team_doctor_effects(v_club_id);
    end if;

    select hc.id, hc.status
    into v_open_case_id, v_open_case_status
    from public.rider_health_cases hc
    where hc.rider_id = r.id
      and hc.status in ('active', 'recovering')
    order by hc.created_at desc
    limit 1;

    v_explicit_load := coalesce(r.fatigue_load, 0);

    if coalesce(r.participated, false) = true and v_explicit_load = 0 then
      v_implicit_legacy_load := 12;
    else
      v_implicit_legacy_load := 0;
    end if;

    v_total_load := v_explicit_load + v_implicit_legacy_load;

    -- Universal/authoritative race finalization has already written the
    -- stage-specific fatigue_after_stage value into public.riders. Keep the
    -- activity load for workload, heavy-day and overload-risk semantics, but
    -- do not add that same race load to fatigue for a second time overnight.
    if coalesce(r.authoritative_race_fatigue_applied, false) then
      v_fatigue_load_to_apply := 0;
    else
      v_fatigue_load_to_apply := v_total_load;
    end if;

    v_total_recovery_bonus := coalesce(r.recovery_bonus, 0);
    v_travel_fatigue_delta := coalesce(r.travel_fatigue_delta, 0);

    v_had_heavy_load := v_total_load >= 13;

    if v_had_heavy_load then
      v_consecutive_heavy_days := coalesce(r.consecutive_heavy_days, 0) + 1;
    else
      v_consecutive_heavy_days := 0;
    end if;

    if v_consecutive_heavy_days <= 1 then
      v_consecutive_heavy_bonus := 0;
    elsif v_consecutive_heavy_days = 2 then
      v_consecutive_heavy_bonus := 3;
    elsif v_consecutive_heavy_days = 3 then
      v_consecutive_heavy_bonus := 6;
    else
      v_consecutive_heavy_bonus := 9;
    end if;

    if r.birth_date is not null then
      v_age_years := extract(year from age(v_processed_date, r.birth_date))::int;
    else
      v_age_years := null;
    end if;

    -- A race whose direct fatigue increment is suppressed above is still an
    -- activity day, not a rest day. The authoritative race engine already owns
    -- the stage fatigue increment; the consecutive-heavy-day streak remains an
    -- overload/health-risk signal but must not add a second race-fatigue charge.
    v_rested := v_total_load = 0;
    v_training_camp_today := r.activity_type = 'training_camp';

    -- Apply the dated race-night recovery curve only to authoritative race days.
    -- Keep rest/training/camp and approved staff/health modifiers unchanged.
    if coalesce(r.authoritative_race_fatigue_applied, false) then
      v_daily_recovery := private.race_night_recovery_for_date_v2(v_processed_date, r.fatigue, r.recovery_stat, r.morale_value);
    else
      v_daily_recovery := round(
        6
        + (least(greatest(r.recovery_stat, 0), 100) * 0.1)
        + case when v_rested then 2 else 0 end
        + case when r.morale_value >= 80 then 1 else 0 end
        - case when r.morale_value < 40 then 1 else 0 end
        - case when coalesce(v_age_years, 25) >= 31 then 1 else 0 end
        - case when v_training_camp_today then 1 else 0 end
      )::int;
    end if;

    v_daily_recovery :=
      greatest(3, v_daily_recovery)
      + v_total_recovery_bonus
      + coalesce(v_doctor_daily_recovery_bonus, 0);

    if public.team_residential_campus_active_v1(v_club_id)
       and exists(select 1 from public.clubs c where c.id=v_club_id and c.club_type='developing') then
      v_daily_recovery:=round(v_daily_recovery*1.05)::integer;
    end if;

    v_new_fatigue := greatest(
      0,
      least(
        100,
        round(
          coalesce(r.fatigue, 0)
          + v_fatigue_load_to_apply
          + case
              when coalesce(r.authoritative_race_fatigue_applied, false) then 0
              else v_consecutive_heavy_bonus
            end
          - v_daily_recovery
        )::int
      )
    );

    if v_travel_fatigue_delta > 0 then
      if public.team_residential_campus_active_v1(v_club_id)
       and exists(select 1 from public.clubs c where c.id=v_club_id and c.club_type='developing') then
      v_daily_recovery:=round(v_daily_recovery*1.05)::integer;
    end if;

    v_new_fatigue := greatest(0, least(100, v_new_fatigue + v_travel_fatigue_delta));
    end if;

    v_outcome := 'none';

    if v_open_case_id is null then
      -- Keep the raw activity load here: overload risk intentionally combines
      -- current fatigue with acute workload even when the direct race fatigue
      -- increment was already persisted by the authoritative race engine.
      v_overload_score :=
        v_new_fatigue
        + v_total_load
        + v_consecutive_heavy_bonus
        - (r.resistance_stat * 0.15)
        - (r.recovery_stat * 0.10);

      v_overload_score :=
        round(
          v_overload_score
          * coalesce(v_coach_overload_risk_multiplier, 1.0)
          * coalesce(v_doctor_risk_multiplier, 1.0)
          * public.health_get_medical_center_risk_multiplier_v1(v_club_id)
          * case
              when r.activity_type = 'training' then public.training_center_training_risk_multiplier_v1(v_club_id)
              else 1.0
            end
        )::int;

      v_roll := random() * 10.0; -- phase11e: 10x lower fatigue-overload health-event frequency

      if v_overload_score >= 90 and v_overload_score < 105 then
        if v_roll < 0.01 then
          v_outcome := 'injury';
        elsif v_roll < 0.02 then
          v_outcome := 'sickness';
        end if;
      elsif v_overload_score >= 105 and v_overload_score < 120 then
        if v_roll < 0.025 then
          v_outcome := 'injury';
        elsif v_roll < 0.045 then
          v_outcome := 'sickness';
        end if;
      elsif v_overload_score >= 120 then
        if v_roll < 0.05 then
          v_outcome := 'injury';
        elsif v_roll < 0.08 then
          v_outcome := 'sickness';
        end if;
      end if;
    end if;

    if v_open_case_id is not null then
      update public.riders
      set
        fatigue = v_new_fatigue,
        fatigue_updated_on = v_processed_date,
        consecutive_heavy_days = v_consecutive_heavy_days
      where id = r.id;

    elsif v_outcome <> 'none' then
      v_downtime_roll := random();

      if r.recovery_stat >= 80 then
        v_recovery_modifier := -1;
      elsif r.recovery_stat <= 35 then
        v_recovery_modifier := 1;
      else
        v_recovery_modifier := 0;
      end if;

      if v_outcome = 'sickness' then
        if v_downtime_roll < 0.70 then
          v_case_code := 'cold';
          v_severity := 'minor';
          v_active_days := greatest(2, 3 + v_recovery_modifier);
          v_recovery_days := 1;
          v_fatigue_floor := 20;
        elsif v_downtime_roll < 0.95 then
          v_case_code := 'flu';
          v_severity := 'moderate';
          v_active_days := greatest(2, 5 + v_recovery_modifier);
          v_recovery_days := 2;
          v_fatigue_floor := 30;
        else
          v_case_code := 'viral_illness';
          v_severity := 'major';
          v_active_days := greatest(3, 8 + v_recovery_modifier);
          v_recovery_days := 3;
          v_fatigue_floor := 35;
        end if;
      else
        if v_downtime_roll < 0.60 then
          v_case_code := 'minor_strain';
          v_severity := 'minor';
          v_active_days := greatest(3, 4 + v_recovery_modifier);
          v_recovery_days := 2;
          v_fatigue_floor := 25;
        elsif v_downtime_roll < 0.90 then
          v_case_code := 'muscle_strain';
          v_severity := 'moderate';
          v_active_days := greatest(4, 8 + v_recovery_modifier);
          v_recovery_days := 3;
          v_fatigue_floor := 30;
        else
          v_case_code := 'fracture';
          v_severity := 'major';
          v_active_days := greatest(6, 15 + v_recovery_modifier);
          v_recovery_days := 5;
          v_fatigue_floor := 40;
        end if;
      end if;

      v_active_days :=
        greatest(
          1,
          ceil(v_active_days * coalesce(v_doctor_recovery_duration_multiplier, 1.0))::int
        );

      v_recovery_days :=
        greatest(
          0,
          ceil(v_recovery_days * coalesce(v_doctor_recovery_duration_multiplier, 1.0))::int
        );

      v_fatigue_floor :=
        greatest(
          0,
          v_fatigue_floor - coalesce(v_doctor_fatigue_floor_reduction, 0)
        );

      perform public.create_rider_health_case(
        r.id,
        v_outcome,
        v_case_code,
        v_severity,
        'fatigue_overload',
        v_current_game_date,
        v_active_days,
        v_recovery_days,
        v_fatigue_floor::smallint
      );

      update public.riders
      set
        fatigue = v_new_fatigue,
        fatigue_updated_on = v_processed_date,
        consecutive_heavy_days = v_consecutive_heavy_days
      where id = r.id;

    else
      if r.unavailable_until is not null
         and r.unavailable_reason is not null
         and r.unavailable_until >= v_current_game_date then
        v_legacy_status :=
          case
            when r.unavailable_reason = 'injury' then 'injured'
            when r.unavailable_reason = 'sickness' then 'sick'
            else 'fit'
          end;

        update public.riders
        set
          fatigue = v_new_fatigue,
          fatigue_updated_on = v_processed_date,
          consecutive_heavy_days = v_consecutive_heavy_days,
          availability_status = v_legacy_status
        where id = r.id;

      else
        v_legacy_status :=
          case
            when v_new_fatigue >= 60 then 'not_fully_fit'
            else 'fit'
          end;

        update public.riders
        set
          fatigue = v_new_fatigue,
          fatigue_updated_on = v_processed_date,
          consecutive_heavy_days = v_consecutive_heavy_days,
          availability_status = v_legacy_status,
          unavailable_until = null,
          unavailable_reason = null
        where id = r.id;
      end if;
    end if;
  end loop;

  return;
end;
$function$;
reset check_function_bodies;
