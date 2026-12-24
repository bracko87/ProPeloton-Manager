-- Production function definitions only; no real rider records or credentials.
set check_function_bodies = off;
CREATE OR REPLACE FUNCTION public.add_rider_attribute_progress_delta(p_rider_id uuid, p_attribute_code text, p_delta numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_delta numeric;
begin
  if p_delta is null or p_delta = 0 then
    return;
  end if;

  if p_attribute_code not in (
    'sprint','climbing','time_trial','endurance','flat',
    'recovery','resistance','race_iq','teamwork'
  ) then
    raise exception 'Unsupported attribute code: %', p_attribute_code;
  end if;

  -- Positive growth respects potential headroom. Negative age/inactivity
  -- decline remains unscaled.
  v_delta :=
    case
      when p_delta > 0
        then p_delta * public.rider_potential_headroom_multiplier_v1(p_rider_id)
      else p_delta
    end;

  if v_delta = 0 then
    return;
  end if;

  insert into public.rider_attribute_progress_bank (
    rider_id,
    attribute_code,
    progress_points,
    updated_at,
    created_at
  )
  values (
    p_rider_id,
    p_attribute_code,
    v_delta,
    now(),
    now()
  )
  on conflict (rider_id, attribute_code)
  do update
    set progress_points =
          public.rider_attribute_progress_bank.progress_points
          + excluded.progress_points,
        updated_at = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public.apply_age_decline(p_rider_id uuid, p_age_years integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_age_years is null or p_age_years <= 28 then
    return;
  end if;

  if p_age_years between 29 and 31 then
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',  -0.01);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',       -0.01);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',   -0.01);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', -0.01);

  elsif p_age_years between 32 and 34 then
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',  -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',       -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',   -0.02);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', -0.02);

  elsif p_age_years between 35 and 37 then
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.07);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.07);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.07);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',  -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',       -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',   -0.04);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', -0.04);

  else
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.10);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.10);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.10);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',  -0.06);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',       -0.06);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery',   -0.06);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', -0.06);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',    -0.01);
    perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',   -0.01);
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.apply_inactivity_decay(p_rider_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_current_game_date date;
  v_case record;
  v_days_since_started integer := 0;
  v_physical_decay numeric := 0;
  v_mental_decay numeric := 0;
  v_case_multiplier numeric := 1.0;
begin
  v_current_game_date := coalesce(
    public.get_current_game_date_date(),
    current_date
  );

  select
    hc.id,
    hc.case_type,
    hc.case_code,
    hc.severity,
    hc.status,
    hc.started_on
  into v_case
  from public.rider_health_cases hc
  where hc.rider_id = p_rider_id
    and hc.status in ('active', 'recovering')
  order by
    hc.started_on desc nulls last,
    hc.created_at desc nulls last
  limit 1;

  if v_case.id is not null then
    v_days_since_started := greatest(
      1,
      (v_current_game_date - v_case.started_on) + 1
    );

    -- First two weeks: no skill loss.
    if v_days_since_started < 14 then
      return;
    end if;

    v_case_multiplier :=
      case coalesce(v_case.case_type, 'injury')
        when 'sickness' then 0.60
        else 1.00
      end
      *
      case coalesce(v_case.severity, 'moderate')
        when 'minor' then 0.75
        when 'moderate' then 1.00
        when 'major' then 1.25
        else 1.00
      end;

    v_physical_decay :=
      case
        when v_days_since_started >= 45
          then 0.10
        when v_days_since_started >= 28
          then 0.065
        else 0.035
      end
      * v_case_multiplier;

    v_mental_decay :=
      v_physical_decay * 0.35;

  else
    -- Preserve existing normal inactivity behaviour.
    v_physical_decay := 0.06;
    v_mental_decay := 0.02;
  end if;

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'sprint',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'climbing',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'time_trial',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'endurance',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'flat',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'recovery',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'resistance',
    -1 * v_physical_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'race_iq',
    -1 * v_mental_decay
  );

  perform public.add_rider_attribute_progress_delta(
    p_rider_id,
    'teamwork',
    -1 * v_mental_decay
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.apply_race_experience(p_rider_id uuid, p_race_days integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(p_race_days, 0) <= 0 then
    return;
  end if;

  perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance',  0.015 * p_race_days);
  perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', 0.015 * p_race_days);
  perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq',    0.020 * p_race_days);
  perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork',   0.010 * p_race_days);
end;
$function$;

CREATE OR REPLACE FUNCTION public.apply_regular_training_off_focus_decay(p_rider_id uuid, p_focus_code text, p_training_days integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_factor numeric;
  v_decay_multiplier numeric := 1.0;
  v_club_id uuid;
  v_effect record;
begin
  if coalesce(p_training_days, 0) <= 0 then return; end if;
  if p_training_days <= 2 then return; end if;

  v_factor := (p_training_days::numeric - 2.0) / 5.0;

  select cr.club_id
  into v_club_id
  from public.club_riders cr
  join public.clubs c on c.id = cr.club_id and c.deleted_at is null
  where cr.rider_id = p_rider_id
  limit 1;

  if v_club_id is not null then
    select * into v_effect
    from public.get_youth_academy_effects(v_club_id)
    limit 1;

    if found and coalesce(v_effect.is_developing_team, false) is true then
      v_decay_multiplier := greatest(
        0,
        1 - coalesce(v_effect.youth_off_focus_decay_reduction_bps, 0)::numeric / 10000.0
      );
    end if;
  end if;

  case coalesce(lower(p_focus_code), 'general')
    when 'sprint' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',    -0.008 * v_factor * v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.004 * v_factor * v_decay_multiplier);
    when 'climbing' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.010 * v_factor * v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat',       -0.005 * v_factor * v_decay_multiplier);
    when 'flat' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.007 * v_factor * v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', -0.003 * v_factor * v_decay_multiplier);
    when 'time_trial' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint',     -0.005 * v_factor * v_decay_multiplier);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing',   -0.005 * v_factor * v_decay_multiplier);
    else
      return;
  end case;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_weekly_rider_development_for_window(p_week_start date, p_week_end date, p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$declare
  r record;
  rt record;
  cp record;

  v_age_years integer;
  v_race_days integer;
  v_meaningful_days integer;

  v_regular_days integer;
  v_regular_value numeric;

  v_camp_days integer;
  v_camp_value numeric;

  v_old_sprint integer;
  v_old_climbing integer;
  v_old_time_trial integer;
  v_old_endurance integer;
  v_old_flat integer;
  v_old_recovery integer;
  v_old_resistance integer;
  v_old_race_iq integer;
  v_old_teamwork integer;
  v_old_overall integer;

  v_new_sprint integer;
  v_new_climbing integer;
  v_new_time_trial integer;
  v_new_endurance integer;
  v_new_flat integer;
  v_new_recovery integer;
  v_new_resistance integer;
  v_new_race_iq integer;
  v_new_teamwork integer;
  v_new_overall integer;

  v_changed_attributes jsonb;
  v_positive_changes integer;
  v_negative_changes integer;
  v_total_net_change integer;
  v_overall_delta integer;
  v_primary_source text;
  v_processed_at timestamptz;

  v_processed_riders integer := 0;
  v_summary_rows integer := 0;
begin
  if p_week_start is null or p_week_end is null then
    raise exception 'week_start and week_end are required';
  end if;

  if p_week_start > p_week_end then
    raise exception 'week_start must be <= week_end';
  end if;

  if (p_week_end - p_week_start) <> 6 then
    raise exception 'weekly window must be exactly 7 days (start..end)';
  end if;

  if exists (
    select 1
    from public.weekly_rider_development_log
    where week_start_date = p_week_start
      and week_end_date = p_week_end
  ) and not coalesce(p_force, false) then
    return jsonb_build_object(
      'ok', true,
      'skipped', true,
      'reason', 'already_processed',
      'week_start_date', p_week_start,
      'week_end_date', p_week_end
    );
  end if;

  if coalesce(p_force, false) then
    delete from public.rider_weekly_skill_changes
    where week_start_date = p_week_start
      and week_end_date = p_week_end;

    delete from public.weekly_rider_development_log
    where week_start_date = p_week_start
      and week_end_date = p_week_end;
  end if;

  for r in
    select id, birth_date
    from public.riders
  loop
    v_processed_riders := v_processed_riders + 1;
    v_processed_at := now();

    v_meaningful_days := 0;
    v_regular_days := 0;
    v_regular_value := 0;
    v_camp_days := 0;
    v_camp_value := 0;
    v_race_days := 0;

    select
      coalesce(sprint, 0),
      coalesce(climbing, 0),
      coalesce(time_trial, 0),
      coalesce(endurance, 0),
      coalesce(flat, 0),
      coalesce(recovery, 0),
      coalesce(resistance, 0),
      coalesce(race_iq, 0),
      coalesce(teamwork, 0),
      coalesce(overall, 0)
    into
      v_old_sprint,
      v_old_climbing,
      v_old_time_trial,
      v_old_endurance,
      v_old_flat,
      v_old_recovery,
      v_old_resistance,
      v_old_race_iq,
      v_old_teamwork,
      v_old_overall
    from public.riders
    where id = r.id;

    if r.birth_date is not null then
      v_age_years := extract(year from age(p_week_end, r.birth_date))::int;
    else
      v_age_years := null;
    end if;

    perform public.apply_age_decline(r.id, v_age_years);

    for rt in
      select
        coalesce(a.metadata->>'focus_code', 'general') as focus_code,
        sum(
          coalesce(
            (a.metadata->>'development_value_base')::numeric,
            case coalesce(a.intensity, 'normal')
              when 'light' then 0.004
              when 'hard' then 0.010
              else 0.007
            end
          )
          * coalesce((a.metadata->>'weather_modifier')::numeric, 1)
          * coalesce((a.metadata->>'availability_modifier')::numeric, 1)
        ) as total_value,
        count(*)::int as days_count
      from public.rider_daily_activity a
      where a.rider_id = r.id
        and a.activity_date between p_week_start and p_week_end
        and a.source = 'regular_training'
        and a.activity_type = 'training'
        and coalesce((a.metadata->>'development_eligible')::boolean, true) = true
      group by 1
    loop
      v_meaningful_days := v_meaningful_days + rt.days_count;
      v_regular_days := v_regular_days + rt.days_count;
      v_regular_value := v_regular_value + coalesce(rt.total_value, 0);

      perform public.apply_focus_progress(r.id, rt.focus_code, rt.total_value);
      perform public.apply_regular_training_off_focus_decay(r.id, rt.focus_code, rt.days_count);
    end loop;

    for cp in
      select
        coalesce(a.metadata->>'focus_code', a.metadata->>'camp_type', 'general') as focus_code,
        sum(
          coalesce(
            (a.metadata->>'development_value_base')::numeric,
            0.080
          )
          * coalesce((a.metadata->>'training_modifier')::numeric, 1)
          * case when coalesce((a.metadata->>'missed_day')::boolean, false) then 0 else 1 end
        ) as total_value,
        count(*)::int as days_count
      from public.rider_daily_activity a
      where a.rider_id = r.id
        and a.activity_date between p_week_start and p_week_end
        and a.activity_type = 'training_camp'
        and coalesce((a.metadata->>'development_eligible')::boolean, true) = true
      group by 1
    loop
      v_meaningful_days := v_meaningful_days + cp.days_count;
      v_camp_days := v_camp_days + cp.days_count;
      v_camp_value := v_camp_value + coalesce(cp.total_value, 0);

      perform public.apply_focus_progress(r.id, cp.focus_code, cp.total_value);
    end loop;

    select count(*)
    into v_race_days
    from public.rider_daily_activity a
    where a.rider_id = r.id
      and a.activity_date between p_week_start and p_week_end
      and a.activity_type = 'race';

    if coalesce(v_race_days, 0) > 0 then
      v_meaningful_days := v_meaningful_days + v_race_days;
      perform public.apply_race_experience(r.id, v_race_days);
    end if;

    if v_meaningful_days = 0 then
      perform public.apply_inactivity_decay(r.id);
    end if;

    perform public.resolve_rider_attribute_progress_bank(r.id);

    select
      coalesce(sprint, 0),
      coalesce(climbing, 0),
      coalesce(time_trial, 0),
      coalesce(endurance, 0),
      coalesce(flat, 0),
      coalesce(recovery, 0),
      coalesce(resistance, 0),
      coalesce(race_iq, 0),
      coalesce(teamwork, 0),
      coalesce(overall, 0)
    into
      v_new_sprint,
      v_new_climbing,
      v_new_time_trial,
      v_new_endurance,
      v_new_flat,
      v_new_recovery,
      v_new_resistance,
      v_new_race_iq,
      v_new_teamwork,
      v_new_overall
    from public.riders
    where id = r.id;

    insert into public.rider_weekly_skill_changes (
      week_end_date,
      week_start_date,
      rider_id,
      attribute_code,
      old_value,
      new_value,
      delta_value,
      processed_at
    )
    select
      p_week_end,
      p_week_start,
      r.id,
      x.attribute_code,
      x.old_value::smallint,
      x.new_value::smallint,
      (x.new_value - x.old_value)::smallint,
      v_processed_at
    from (
      values
        ('sprint',      v_old_sprint,      v_new_sprint),
        ('climbing',    v_old_climbing,    v_new_climbing),
        ('time_trial',  v_old_time_trial,  v_new_time_trial),
        ('endurance',   v_old_endurance,   v_new_endurance),
        ('flat',        v_old_flat,        v_new_flat),
        ('recovery',    v_old_recovery,    v_new_recovery),
        ('resistance',  v_old_resistance,  v_new_resistance),
        ('race_iq',     v_old_race_iq,     v_new_race_iq),
        ('teamwork',    v_old_teamwork,    v_new_teamwork),
        ('overall',     v_old_overall,     v_new_overall)
    ) as x(attribute_code, old_value, new_value)
    where x.new_value is distinct from x.old_value;

    with delta_rows as (
      select *
      from (
        values
          ('sprint',      v_old_sprint,      v_new_sprint),
          ('climbing',    v_old_climbing,    v_new_climbing),
          ('time_trial',  v_old_time_trial,  v_new_time_trial),
          ('endurance',   v_old_endurance,   v_new_endurance),
          ('flat',        v_old_flat,        v_new_flat),
          ('recovery',    v_old_recovery,    v_new_recovery),
          ('resistance',  v_old_resistance,  v_new_resistance),
          ('race_iq',     v_old_race_iq,     v_new_race_iq),
          ('teamwork',    v_old_teamwork,    v_new_teamwork)
      ) as d(attribute_code, old_value, new_value)
      where d.new_value is distinct from d.old_value
    )
    select
      coalesce(
        jsonb_agg(
          jsonb_build_object(
            'attribute_code', attribute_code,
            'old_value', old_value,
            'new_value', new_value,
            'delta_value', (new_value - old_value)
          )
          order by attribute_code
        ),
        '[]'::jsonb
      ),
      count(*) filter (where (new_value - old_value) > 0),
      count(*) filter (where (new_value - old_value) < 0),
      coalesce(sum(new_value - old_value), 0)
    into
      v_changed_attributes,
      v_positive_changes,
      v_negative_changes,
      v_total_net_change
    from delta_rows;

    v_overall_delta := coalesce(v_new_overall, 0) - coalesce(v_old_overall, 0);

    v_primary_source :=
      case
        when v_camp_days > 0 and v_camp_value >= v_regular_value then 'training_camp'
        when v_regular_days > 0 then 'regular_training'
        when coalesce(v_race_days, 0) > 0 then 'race_experience'
        when v_meaningful_days = 0 then 'inactivity_decay'
        else 'mixed'
      end;

    insert into public.rider_weekly_skill_changes (
      week_end_date,
      week_start_date,
      rider_id,
      attribute_code,
      old_value,
      new_value,
      delta_value,
      processed_at,
      primary_source,
      source_summary,
      changed_attributes,
      positive_changes,
      negative_changes,
      total_net_change,
      overall_delta
    )
    values (
      p_week_end,
      p_week_start,
      r.id,
      '__summary__',
      0,
      0,
      0,
      v_processed_at,
      v_primary_source,
      jsonb_build_object(
        'regular_training_days', v_regular_days,
        'regular_training_value', round(coalesce(v_regular_value, 0), 4),
        'training_camp_days', v_camp_days,
        'training_camp_value', round(coalesce(v_camp_value, 0), 4),
        'race_days', coalesce(v_race_days, 0),
        'meaningful_days', v_meaningful_days,
        'had_inactivity_decay', (v_meaningful_days = 0),
        'age_years', v_age_years
      ),
      coalesce(v_changed_attributes, '[]'::jsonb),
      coalesce(v_positive_changes, 0),
      coalesce(v_negative_changes, 0),
      coalesce(v_total_net_change, 0),
      coalesce(v_overall_delta, 0)
    );

    v_summary_rows := v_summary_rows + 1;
  end loop;

  insert into public.weekly_rider_development_log (
    week_end_date,
    week_start_date,
    processed_at
  )
  values (
    p_week_end,
    p_week_start,
    now()
  );

  return jsonb_build_object(
    'ok', true,
    'week_start_date', p_week_start,
    'week_end_date', p_week_end,
    'processed_riders', v_processed_riders,
    'summary_rows', v_summary_rows,
    'forced', coalesce(p_force, false)
  );
end;$function$;

CREATE OR REPLACE FUNCTION public.resolve_rider_attribute_progress_bank(p_rider_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b record;
  v_current_value integer;
  v_spend integer;
  v_target_value integer;
  v_applied integer;
begin
  for b in
    select attribute_code, progress_points
    from public.rider_attribute_progress_bank
    where rider_id = p_rider_id
  loop
    v_spend := trunc(b.progress_points);

    if v_spend = 0 then
      continue;
    end if;

    execute format(
      'select %I from public.riders where id = $1',
      b.attribute_code
    )
    into v_current_value
    using p_rider_id;

    v_target_value := greatest(0, least(100, coalesce(v_current_value, 0) + v_spend));
    v_applied := v_target_value - coalesce(v_current_value, 0);

    if v_applied <> 0 then
      execute format(
        'update public.riders set %I = $1 where id = $2',
        b.attribute_code
      )
      using v_target_value, p_rider_id;
    end if;

    if v_target_value in (0, 100) then
      update public.rider_attribute_progress_bank
      set progress_points = 0,
          updated_at = now()
      where rider_id = p_rider_id
        and attribute_code = b.attribute_code;
    else
      update public.rider_attribute_progress_bank
      set progress_points = progress_points - v_applied,
          updated_at = now()
      where rider_id = p_rider_id
        and attribute_code = b.attribute_code;
    end if;
  end loop;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rider_potential_headroom_multiplier_v1(p_rider_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
with rider as (
  select
    r.id,
    coalesce(r.overall,0)::numeric as overall,
    r.potential::numeric as potential,
    least(
      96::numeric,
      greatest(
        60::numeric,
        round(50::numeric + coalesce(r.potential,65)::numeric * 0.50)
      )
    ) as projected_ceiling
  from public.riders r
  where r.id=p_rider_id
)
select case
  when rider.id is null or rider.potential is null then 1.0000::numeric
  when rider.overall <= rider.projected_ceiling-15 then 1.0000
  when rider.overall <= rider.projected_ceiling-10 then 0.9000
  when rider.overall <= rider.projected_ceiling-6  then 0.7500
  when rider.overall <= rider.projected_ceiling-3  then 0.5500
  when rider.overall <= rider.projected_ceiling    then 0.3500
  when rider.overall <= rider.projected_ceiling+3  then 0.1800
  when rider.overall <= rider.projected_ceiling+6  then 0.0800
  else 0.0300
end::numeric
from rider
union all
select 1.0000::numeric
where not exists(select 1 from rider)
limit 1;
$function$;

CREATE OR REPLACE FUNCTION public.trg_apply_regular_training_staff_boosts()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_birth_date date;
  v_rider_age integer := 0;

  v_training_multiplier numeric := 1.0;
  v_development_multiplier numeric := 1.0;
  v_youth_multiplier numeric := 1.0;
  v_applied_youth_multiplier numeric := 1.0;
  v_combined_multiplier numeric := 1.0;

  v_base_before_staff numeric := 0;
  v_final_development_value numeric := 0;
  v_staff_bonus_added numeric := 0;
  v_staff_bonus_pct numeric := 0;
begin
  if new.source is distinct from 'regular_training' then
    return new;
  end if;

  if coalesce(new.activity_type, '') <> 'training' then
    return new;
  end if;

  if coalesce(new.participated, false) = false then
    return new;
  end if;

  if lower(coalesce(new.metadata->>'development_eligible', 'true')) in ('false', '0', 'no') then
    return new;
  end if;

  if lower(coalesce(new.metadata->>'regular_staff_boost_applied', 'false')) in ('true', '1', 'yes') then
    return new;
  end if;

  v_base_before_staff := coalesce(
    nullif(new.metadata->>'base_development_before_staff', '')::numeric,
    nullif(new.metadata->>'development_value_base', '')::numeric,
    0
  );

  if v_base_before_staff <= 0 then
    return new;
  end if;

  select
    cr.club_id,
    r.birth_date
  into
    v_club_id,
    v_birth_date
  from public.club_riders cr
  join public.riders r
    on r.id = cr.rider_id
  join public.clubs c
    on c.id = cr.club_id
  where cr.rider_id = new.rider_id
    and c.deleted_at is null
  limit 1;

  if v_club_id is null then
    return new;
  end if;

  select
    coalesce(e.training_efficiency_multiplier, 1.0),
    coalesce(e.development_multiplier, 1.0),
    coalesce(e.youth_dev_multiplier, 1.0)
  into
    v_training_multiplier,
    v_development_multiplier,
    v_youth_multiplier
  from public.get_head_coach_effects(v_club_id) e
  limit 1;

  v_training_multiplier := coalesce(v_training_multiplier, 1.0);
  v_development_multiplier := coalesce(v_development_multiplier, 1.0);
  v_youth_multiplier := coalesce(v_youth_multiplier, 1.0);

  if v_birth_date is not null and new.activity_date is not null then
    v_rider_age := extract(year from age(new.activity_date, v_birth_date))::int;
  end if;

  if v_rider_age > 0 and v_rider_age <= 23 then
    v_applied_youth_multiplier := v_youth_multiplier;
  else
    v_applied_youth_multiplier := 1.0;
  end if;

  v_combined_multiplier :=
    v_training_multiplier
    * v_development_multiplier
    * v_applied_youth_multiplier;

  v_final_development_value := round(v_base_before_staff * v_combined_multiplier, 4);
  v_staff_bonus_added := round(v_final_development_value - v_base_before_staff, 4);
  v_staff_bonus_pct := round((v_combined_multiplier - 1.0) * 100.0, 2);

  new.metadata :=
    coalesce(new.metadata, '{}'::jsonb)
    || jsonb_build_object(
      'base_development_before_staff', round(v_base_before_staff, 4),
      'development_value_base', v_final_development_value,
      'staff_development_bonus_pct', v_staff_bonus_pct,
      'staff_bonus_added', v_staff_bonus_added,
      'staff_training_multiplier', round(v_training_multiplier, 4),
      'staff_development_multiplier', round(v_development_multiplier, 4),
      'staff_youth_multiplier', round(v_applied_youth_multiplier, 4),
      'regular_staff_boost_applied', true,
      'regular_staff_boost_version', 'regular_head_coach_staff_boost_v1'
    );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_apply_specialist_facility_regular_training_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_club_id uuid;
  v_bonus_bps integer:=0;
  v_before numeric:=0;
  v_after numeric:=0;
  v_focus text;
begin
  if new.source is distinct from 'regular_training'
     or coalesce(new.activity_type,'')<>'training'
     or coalesce(new.participated,false)=false then
    return new;
  end if;
  if lower(coalesce(new.metadata->>'development_eligible','true'))
     in ('false','0','no') then return new; end if;
  if lower(coalesce(new.metadata->>'specialist_facility_effect_applied','false'))
     in ('true','1','yes') then return new; end if;

  select cr.club_id into v_club_id
  from public.club_riders cr
  join public.clubs c on c.id=cr.club_id and c.deleted_at is null
  where cr.rider_id=new.rider_id
  limit 1;
  if v_club_id is null then return new; end if;

  v_focus:=lower(coalesce(new.metadata->>'focus_code',''));
  v_bonus_bps:=public.specialist_training_bonus_bps_v1(v_club_id,v_focus);
  if v_bonus_bps<=0 then return new; end if;

  v_before:=coalesce(nullif(new.metadata->>'development_value_base','')::numeric,0);
  if v_before<=0 then return new; end if;
  v_after:=round(v_before*(1+v_bonus_bps::numeric/10000.0),4);

  new.metadata:=coalesce(new.metadata,'{}'::jsonb)||jsonb_build_object(
    'specialist_facility_focus',v_focus,
    'specialist_facility_bonus_bps',v_bonus_bps,
    'development_before_specialist_facility',round(v_before,4),
    'development_value_base',v_after,
    'specialist_facility_effect_applied',true,
    'specialist_facility_effect_version','specialist_facilities_v1'
  );
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_apply_training_center_regular_training_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_club_id uuid;
  v_effect record;
  v_development_before numeric := 0;
  v_staff_bonus_added numeric := 0;
  v_staff_bonus_extra numeric := 0;
  v_development_after numeric := 0;
  v_fatigue_before integer := 0;
begin
  if new.source is distinct from 'regular_training'
     or coalesce(new.activity_type, '') <> 'training'
     or coalesce(new.participated, false) = false then
    return new;
  end if;

  if lower(coalesce(new.metadata->>'training_center_effect_applied', 'false')) in ('true', '1', 'yes') then
    return new;
  end if;

  select cr.club_id
  into v_club_id
  from public.club_riders cr
  where cr.rider_id = new.rider_id
  limit 1;

  if v_club_id is null then return new; end if;

  select * into v_effect
  from public.get_training_center_effects(v_club_id);

  if not found then return new; end if;

  v_development_before := coalesce(nullif(new.metadata->>'development_value_base', '')::numeric, 0);
  v_staff_bonus_added := coalesce(nullif(new.metadata->>'staff_bonus_added', '')::numeric, 0);
  v_staff_bonus_extra := round(
    v_staff_bonus_added * coalesce(v_effect.coaching_effectiveness_bonus_bps, 0)::numeric / 10000.0,
    4
  );
  v_development_after := round(
    (v_development_before + v_staff_bonus_extra)
    * (1 + coalesce(v_effect.training_development_bonus_bps, 0)::numeric / 10000.0),
    4
  );

  v_fatigue_before := coalesce(new.fatigue_load, 0);
  new.fatigue_load := greatest(
    0,
    v_fatigue_before - coalesce(v_effect.training_fatigue_reduction_points, 0)
  );

  new.metadata := coalesce(new.metadata, '{}'::jsonb) || jsonb_build_object(
    'training_center_level', v_effect.training_center_level,
    'training_center_development_bonus_bps', v_effect.training_development_bonus_bps,
    'training_center_coaching_effectiveness_bonus_bps', v_effect.coaching_effectiveness_bonus_bps,
    'training_center_fatigue_reduction_points', v_effect.training_fatigue_reduction_points,
    'training_center_risk_reduction_bps', v_effect.training_risk_reduction_bps,
    'development_before_training_center', round(v_development_before, 4),
    'training_center_staff_bonus_extra', v_staff_bonus_extra,
    'development_value_base', v_development_after,
    'fatigue_load_before_training_center', v_fatigue_before,
    'training_center_effect_applied', true,
    'training_center_effect_version', 'training_center_gameplay_v1'
  );

  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_apply_youth_academy_regular_training_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_club_id uuid;
  v_effect record;
  v_before numeric := 0;
  v_after numeric := 0;
begin
  if new.source is distinct from 'regular_training'
     or coalesce(new.activity_type, '') <> 'training'
     or coalesce(new.participated, false) = false then
    return new;
  end if;

  if lower(coalesce(new.metadata->>'development_eligible', 'true')) in ('false', '0', 'no') then
    return new;
  end if;

  if lower(coalesce(new.metadata->>'youth_academy_effect_applied', 'false')) in ('true', '1', 'yes') then
    return new;
  end if;

  select cr.club_id
  into v_club_id
  from public.club_riders cr
  join public.clubs c on c.id = cr.club_id and c.deleted_at is null
  where cr.rider_id = new.rider_id
  limit 1;

  if v_club_id is null then return new; end if;

  select * into v_effect
  from public.get_youth_academy_effects(v_club_id)
  limit 1;

  if not found or coalesce(v_effect.is_developing_team, false) is not true then
    return new;
  end if;

  if coalesce(v_effect.youth_regular_training_development_bonus_bps, 0) <= 0 then
    return new;
  end if;

  v_before := coalesce(nullif(new.metadata->>'development_value_base', '')::numeric, 0);
  if v_before <= 0 then return new; end if;

  v_after := round(
    v_before * (1 + coalesce(v_effect.youth_regular_training_development_bonus_bps, 0)::numeric / 10000.0),
    4
  );

  new.metadata := coalesce(new.metadata, '{}'::jsonb) || jsonb_build_object(
    'youth_academy_level', v_effect.youth_academy_level,
    'youth_academy_regular_training_bonus_bps', v_effect.youth_regular_training_development_bonus_bps,
    'youth_academy_race_development_bonus_bps', v_effect.youth_race_development_bonus_bps,
    'youth_academy_head_coach_development_effectiveness_bonus_bps', v_effect.youth_head_coach_development_effectiveness_bonus_bps,
    'youth_academy_off_focus_decay_reduction_bps', v_effect.youth_off_focus_decay_reduction_bps,
    'development_before_youth_academy', round(v_before, 4),
    'development_value_base', v_after,
    'youth_academy_effect_applied', true,
    'youth_academy_effect_version', 'youth_academy_gameplay_v1'
  );

  return new;
end;
$function$;
reset check_function_bodies;
