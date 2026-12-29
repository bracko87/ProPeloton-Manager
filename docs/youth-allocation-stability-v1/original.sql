CREATE OR REPLACE FUNCTION public.run_hourly_game_processors_v1(p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_run_id uuid;
  v_processor_key text;

  v_overdue_completion_result jsonb;
  v_team_list_announcement_result jsonb;
  v_race_day_result jsonb;
  v_youth_race_runtime_result jsonb;
  v_youth_allocation_result jsonb;
  v_youth_health_result jsonb;
  v_final_result jsonb;
  v_measure_start timestamptz;
  v_timings jsonb := '{}'::jsonb;
begin
  select *
  into v_current
  from public.get_current_game_clock_v1()
  limit 1;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'current_game_clock_not_found'
    );
  end if;

  if p_force then
    v_processor_key := concat(
      'hourly_game_processors_force_',
      replace(gen_random_uuid()::text, '-', '')
    );

    insert into public.hourly_game_processor_runs (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number,
      started_at
    )
    values (
      v_processor_key,
      v_current.season_number,
      v_current.month_number,
      v_current.day_number,
      v_current.hour_number,
      v_current.minute_number,
      now()
    )
    returning id into v_run_id;
  else
    v_processor_key := 'hourly_game_processors';

    insert into public.hourly_game_processor_runs (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number,
      started_at
    )
    values (
      v_processor_key,
      v_current.season_number,
      v_current.month_number,
      v_current.day_number,
      v_current.hour_number,
      v_current.minute_number,
      now()
    )
    on conflict (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number
    )
    do nothing
    returning id into v_run_id;

    if v_run_id is null then
      return jsonb_build_object(
        'success', true,
        'skipped', true,
        'reason', 'already_processed_for_this_game_hour',
        'current_game_time_label', v_current.game_time_label
      );
    end if;
  end if;

  begin
    v_measure_start := clock_timestamp();
    select public.complete_overdue_races_by_date_v2()
    into v_overdue_completion_result;
    v_timings := v_timings || jsonb_build_object('overdue_completion', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_team_list_announcements_v1()
    into v_team_list_announcement_result;
    v_timings := v_timings || jsonb_build_object('team_list', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_race_days_v1()
    into v_race_day_result;
    v_timings := v_timings || jsonb_build_object('race_day', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_youth_team_allocations_v2(
      public.get_current_game_date_date()
    )
    into v_youth_allocation_result;
    v_timings := v_timings || jsonb_build_object('youth_allocation', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_youth_race_runtime_v2(
      public.get_current_game_timestamp()::timestamp without time zone
    )
    into v_youth_race_runtime_result;
    v_timings := v_timings || jsonb_build_object('youth_runtime', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.monitor_youth_competition_health_v1()
    into v_youth_health_result;
    v_timings := v_timings || jsonb_build_object('youth_health', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_final_result := jsonb_build_object(
      'success', true,
      'skipped', false,
      'force', p_force,
      'processor_timings_ms', v_timings,
      'processor_key', v_processor_key,
      'current_game_date', v_current.game_date_display,
      'current_game_time_label', v_current.game_time_label,
      'overdue_completion_result', v_overdue_completion_result,
      'team_list_announcement_result', v_team_list_announcement_result,
      'race_day_result', v_race_day_result,
      'youth_team_allocation_result', v_youth_allocation_result,
      'youth_race_runtime_result', v_youth_race_runtime_result,
      'youth_competition_health_result', v_youth_health_result
    );

    update public.hourly_game_processor_runs
    set
      finished_at = now(),
      success = true,
      result = v_final_result
    where id = v_run_id;

    return v_final_result;

  exception when others then
    update public.hourly_game_processor_runs
    set
      finished_at = now(),
      success = false,
      error_message = sqlerrm
    where id = v_run_id;

    return jsonb_build_object(
      'success', false,
      'error', sqlerrm,
      'processor_key', v_processor_key,
      'current_game_time_label', v_current.game_time_label
    );
  end;
end;
$function$;
CREATE OR REPLACE FUNCTION public.process_youth_race_day_v1(p_game_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  s integer:=coalesce(public.get_current_season_number(),1);
  allocations jsonb;
  runtime_result jsonb;
begin
  perform public.ensure_youth_competition_memberships_v1(s);

  if not exists(
    select 1 from public.youth_races
    where season_number=s and metadata->>'calendar_source'='youth_hierarchy_v1'
  ) then
    perform public.seed_youth_race_calendar_for_season_v1(s);
  end if;

  insert into public.youth_academy_settings(
    academy_id,race_entry_decider,race_squad_decider
  )
  select a.id,'u16_head_coach','u16_head_coach'
  from public.youth_academies a
  where a.is_active=true
  on conflict(academy_id) do nothing;

  insert into public.youth_academy_season_budgets(
    academy_id,season_number,season_budget,spent_amount,committed_amount,
    scouting_range,scouting_budget,scouting_committed_amount,initial_allocation
  )
  select a.id,s,100000,0,5000,'local',5000,5000,100000
  from public.youth_academies a
  where a.is_active=true
  on conflict(academy_id,season_number) do nothing;

  allocations:=public.process_youth_team_allocations_v2(p_game_date);
  runtime_result:=public.process_due_youth_race_runtime_v2(
    public.get_current_game_timestamp()::timestamp without time zone
  );

  return jsonb_build_object(
    'game_date',p_game_date,
    'team_allocations',allocations,
    'race_runtime',runtime_result,
    'results_only',true,
    'replay_available',false
  );
end;
$function$;
CREATE OR REPLACE FUNCTION public.process_youth_team_allocations_v2(p_game_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  gd date:=coalesce(p_game_date,public.get_current_game_date_date());
  x record;
  n integer:=0;
  f integer:=0;
  staff_applications integer:=0;
  decision_result jsonb;
  ts timestamptz;
  timings jsonb := '{}'::jsonb;
  runtime_ms numeric := 0;
  field_ms numeric := 0;
begin
  ts:=clock_timestamp();
  perform public.sync_youth_scheduled_race_invitations_v2(
    public.get_current_season_number()
  );
  timings:=timings || jsonb_build_object('sync',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  staff_applications:=private.submit_due_youth_staff_applications_v1(gd);
  timings:=timings || jsonb_build_object('staff',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  decision_result:=private.resolve_due_youth_race_applications_v8(gd);
  timings:=timings || jsonb_build_object('decisions',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  perform private.fill_due_youth_lineups_v1(gd);
  timings:=timings || jsonb_build_object('lineups',round(extract(epoch from clock_timestamp()-ts)*1000,2));

  for x in
    select id,race_date
    from public.youth_races
    where status='scheduled'
      and race_date>gd
      and race_date<=gd+14
    order by race_date,id
  loop
    ts:=clock_timestamp();
    perform private.ensure_youth_race_runtime_v1(x.id);
    runtime_ms:=runtime_ms+extract(epoch from clock_timestamp()-ts)*1000;
    if x.race_date<=gd+7 then
      -- resolve_due_youth_race_applications_v8 already filled this field
      -- after applying all manager/staff decisions. Do not repeat the full
      -- AI candidate scan for the same race in this daily transaction.
      f:=f+1;
    else
      -- Prepare the outer 8-14-day horizon once, without final-fill rules.
    ts:=clock_timestamp();
      perform private.fill_youth_race_field_v2(x.id,gd,false);
    field_ms:=field_ms+extract(epoch from clock_timestamp()-ts)*1000;
    end if;
    n:=n+1;
  end loop;

  return jsonb_build_object(
    'subprocessor_timings_ms',timings || jsonb_build_object('runtime',round(runtime_ms,2),'outer_field',round(field_ms,2)),
    'game_date',gd,
    'application_window_days',150,
    'allocation_window_days',14,
    'decision_days_before_race',7,
    'field_target_minimum',6,
    'field_target_maximum',20,
    'staff_applications',staff_applications,
    'application_decisions',decision_result,
    'races_processed',n,
    'final_decision_window_races',f
  );
end;
$function$;


CREATE OR REPLACE FUNCTION public.process_due_youth_race_runtime_v2(p_game_ts timestamp without time zone DEFAULT NULL::timestamp without time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  now_game timestamp:=coalesce(p_game_ts,public.get_current_game_timestamp()::timestamp);
  x record; stages_done integer:=0; races_done integer:=0;
  v_cancellations jsonb;
begin
  v_cancellations:=private.cancel_underfilled_youth_races_v1(now_game);
  for x in
    select s.race_id,s.stage_number
    from public.youth_race_stages s
    join public.youth_races r on r.id=s.race_id
    where r.status='scheduled'
      and s.status='scheduled'
      and (s.stage_date::timestamp+make_interval(hours=>coalesce(s.planned_start_hour_number,12),mins=>coalesce(s.planned_start_minute,0)))<=now_game
    order by s.stage_date,s.planned_start_hour_number,s.planned_start_minute,s.race_id,s.stage_number
  loop
    perform private.simulate_youth_race_stage_v2(x.race_id,x.stage_number);
    stages_done:=stages_done+1;
  end loop;
  for x in
    select r.id from public.youth_races r
    where r.status='scheduled'
      and exists(select 1 from public.youth_race_stages s where s.race_id=r.id)
      and not exists(select 1 from public.youth_race_stages s where s.race_id=r.id and s.status='scheduled')
      and not exists(select 1 from public.youth_race_processing_log l where l.race_id=r.id)
    order by coalesce(r.race_end_date,r.race_date),r.id
  loop
    perform private.simulate_youth_race_v1(x.id);
    update public.youth_race_invitations set status='expired',responded_on=coalesce(responded_on,now_game::date),updated_at=now()
    where race_id=x.id and status='pending';
    races_done:=races_done+1;
  end loop;
  return jsonb_build_object('game_timestamp',now_game,'stages_processed',stages_done,'races_completed',races_done,'race_cancellations',v_cancellations);
end;
$function$;
