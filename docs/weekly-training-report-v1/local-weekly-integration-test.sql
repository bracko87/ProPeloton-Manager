\set ON_ERROR_STOP on
do $$ begin if current_database() <> 'ppm_weekly_training_test' or inet_server_port() is distinct from 55432 then raise exception 'Isolated database required'; end if; end $$;
begin;
create schema private;
create role anon nologin;
create role authenticated nologin;
create table public.riders(id uuid primary key,birth_date date,sprint int,climbing int,time_trial int,endurance int,flat int,recovery int,resistance int,race_iq int,teamwork int,overall int);
create table public.rider_daily_activity(rider_id uuid,activity_date date,source text,activity_type text,metadata jsonb,intensity text);
create table public.rider_attribute_progress_bank(rider_id uuid,attribute_code text,progress_points numeric,primary key(rider_id,attribute_code));
create table public.weekly_rider_development_log(week_start_date date,week_end_date date,processed_at timestamptz,primary key(week_start_date,week_end_date));
create table public.season_transition_timeline_history_v1(timeline_id uuid,opened_at timestamptz,closed_at timestamptz);
create table public.rider_weekly_skill_changes(week_end_date date,week_start_date date,rider_id uuid,attribute_code text,old_value int,new_value int,delta_value int,processed_at timestamptz,primary_source text,source_summary jsonb,changed_attributes jsonb,positive_changes int,negative_changes int,total_net_change int,overall_delta int);
create function public.get_current_game_date_date() returns date language sql as $$ select date '2000-02-07' $$;
-- Stub downstream effects to isolate the real weekly orchestration.
create function public.apply_focus_progress(uuid,text,numeric) returns void language sql as $$ insert into public.rider_attribute_progress_bank values($1,$2,$3) on conflict(rider_id,attribute_code) do update set progress_points=rider_attribute_progress_bank.progress_points+excluded.progress_points $$;
create function public.apply_race_experience(uuid,integer) returns void language sql as $$ select public.apply_focus_progress($1,'climbing',0.5) $$;
create function public.apply_age_decline(uuid,integer) returns void language plpgsql as $$ begin return; end $$;
create function public.apply_regular_training_off_focus_decay(uuid,text,integer) returns void language plpgsql as $$ begin return; end $$;
create function public.apply_inactivity_decay(uuid) returns void language plpgsql as $$ begin return; end $$;
create function public.resolve_rider_attribute_progress_bank(uuid) returns void language plpgsql as $$ begin return; end $$;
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
end;$function$
;

commit;
\ir ../../supabase/migrations/20261222210000_weekly_development_guard_v1.sql
\ir ../../supabase/migrations/20261222210100_weekly_development_timeline_guard_v1.sql
\ir ../../supabase/migrations/20261222210600_weekly_historical_replay_safety_v1.sql
\ir backend-candidate.sql
begin;
insert into public.riders(id) values('00000000-0000-0000-0000-000000000001');
insert into public.rider_daily_activity values
('00000000-0000-0000-0000-000000000001','2000-01-31','regular_training','training','{"focus_code":"sprint"}','normal'),
('00000000-0000-0000-0000-000000000001','2000-02-01','camp','training_camp','{"focus_code":"endurance"}',null),
('00000000-0000-0000-0000-000000000001','2000-02-02','race','race','{}',null);
do $$
declare j jsonb;
begin
 j:=public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false);
 if (select source_summary->'training_only_progress_v1' from public.rider_weekly_skill_changes where attribute_code='__summary__') is distinct from '["endurance","sprint"]'::jsonb then raise exception 'Training report mismatch'; end if;
 j:=public.process_weekly_rider_development_for_window('2000-01-31','2000-02-06',false);
 if j->>'reason' is distinct from 'already_processed' then raise exception 'Duplicate not skipped'; end if;
 if (select count(*) from public.rider_weekly_skill_changes where attribute_code='__summary__')<>1 then raise exception 'Duplicate report'; end if;
 raise notice 'PASS: actual weekly orchestration, training-only ranked report, duplicate protection';
end $$;
rollback;
-- Fixture schema remains in dedicated test database for inspection.
