-- Review-only operational SQL. Run only after private regression and deployment approval.
BEGIN;
SET LOCAL lock_timeout='3s';
DO $guard$ BEGIN
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.process_youth_race_day_v1(date)'::regprocedure) IS DISTINCT FROM 'b9464797f352b8cfa92285284f9a6cd9' THEN RAISE EXCEPTION 'Unexpected function definition: process_youth_race_day_v1(date)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.process_youth_team_allocations_v2(date)'::regprocedure) IS DISTINCT FROM '5b079508a54a9d5547b6156e393465e6' THEN RAISE EXCEPTION 'Unexpected function definition: process_youth_team_allocations_v2(date)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.run_hourly_game_processors_v1(boolean)'::regprocedure) IS DISTINCT FROM '1cb021705b5319971fe0228b0ac69cba' THEN RAISE EXCEPTION 'Unexpected function definition: run_hourly_game_processors_v1(boolean)'; END IF;
IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.process_due_youth_race_runtime_v2(timestamp without time zone)'::regprocedure) IS DISTINCT FROM 'ae8490d90b008e48ef069a49faaf30b9' THEN RAISE EXCEPTION 'Unexpected youth runtime function'; END IF;
END $guard$;

CREATE TABLE private.ppm_youth_allocation_worker_state_v1 (
 singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
 last_attempt_at timestamptz, last_success_at timestamptz,
 last_success_game_date date, last_success_game_at timestamp,
 last_reason text, last_error text, last_result jsonb
);
REVOKE ALL ON TABLE private.ppm_youth_allocation_worker_state_v1 FROM PUBLIC, anon, authenticated;
INSERT INTO private.ppm_youth_allocation_worker_state_v1(singleton) VALUES(true);
CREATE FUNCTION private.ppm_youth_allocation_worker_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO pg_catalog AS $worker$
DECLARE
  gd date;
  game_at timestamp;
  state private.ppm_youth_allocation_worker_state_v1%ROWTYPE;
  due_human boolean := false;
  under_target boolean := false;
  reason text;
  result jsonb;
BEGIN
  -- No locks on game_state; the clock and youth race runtime continue independently.
  IF NOT pg_try_advisory_xact_lock(hashtext('ppm_youth_allocation_worker_v1')::bigint) THEN
    RETURN jsonb_build_object('status','already_running');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.game_state WHERE id=true AND NOT is_paused)
     OR NOT EXISTS (SELECT 1 FROM public.game_clock_config WHERE id=true AND NOT is_paused) THEN
    RETURN jsonb_build_object('status','paused_or_uninitialized');
  END IF;
  game_at := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
  gd := game_at::date;
  IF gd IS NULL THEN RETURN jsonb_build_object('status','clock_unavailable'); END IF;
  SELECT * INTO STRICT state FROM private.ppm_youth_allocation_worker_state_v1 WHERE singleton;
  -- Persist completed/failed attempts, so restarts do not repeat expensive scans.
  IF state.last_attempt_at IS NOT NULL AND state.last_success_at IS DISTINCT FROM state.last_attempt_at
     AND clock_timestamp() - state.last_attempt_at < interval '10 minutes' THEN
    RETURN jsonb_build_object('status','retry_backoff');
  END IF;
  -- Do not start a batch near an imminent stage; due stages retain precedence.
  IF EXISTS (
    SELECT 1 FROM public.youth_race_stages s JOIN public.youth_races r ON r.id=s.race_id
    WHERE r.status='scheduled' AND s.status='scheduled'
      AND s.stage_date::timestamp + make_interval(hours=>coalesce(s.planned_start_hour_number,12),mins=>coalesce(s.planned_start_minute,0))
          <= game_at + interval '10 minutes'
  ) THEN RETURN jsonb_build_object('status','race_runtime_priority'); END IF;

  IF state.last_success_game_date IS DISTINCT FROM gd THEN
    reason := 'daily';
  ELSE
    -- A new due human application is never held until tomorrow's scan.
    SELECT EXISTS (
      SELECT 1 FROM public.youth_race_invitations i
      JOIN public.youth_races r ON r.id=i.race_id
      JOIN public.youth_academies a ON a.id=i.academy_id
      WHERE r.status='scheduled' AND r.race_date>gd AND r.race_date<=gd+7
        AND i.status='pending' AND NOT a.is_ai
        AND (coalesce((i.metadata->>'manual_manager_application')::boolean,false)
             OR coalesce((i.metadata->>'staff_application')::boolean,false))
    ) INTO due_human;
    IF due_human THEN
      reason := 'due_human_application';
    ELSIF game_at >= state.last_success_game_at + interval '6 hours' THEN
      SELECT EXISTS (
        SELECT 1 FROM public.youth_races r
        WHERE r.status='scheduled' AND r.race_date>gd AND r.race_date<=gd+14
          AND (SELECT count(*) FROM public.youth_race_entries e
               WHERE e.race_id=r.id AND e.status IN ('entered','completed'))
              < least(coalesce(r.team_limit,20), greatest(6,coalesce(r.target_teams,20)))
      ) INTO under_target;
      IF under_target THEN reason := 'underfilled_retry'; END IF;
    END IF;
  END IF;
  IF reason IS NULL THEN RETURN jsonb_build_object('status','not_due'); END IF;

  UPDATE private.ppm_youth_allocation_worker_state_v1
     SET last_attempt_at=clock_timestamp(),last_reason=reason,last_error=NULL
   WHERE singleton RETURNING * INTO state;
  BEGIN
    result := public.process_youth_team_allocations_v2(gd);
    UPDATE private.ppm_youth_allocation_worker_state_v1
       SET last_success_at=state.last_attempt_at,last_success_game_date=gd,
           last_success_game_at=game_at,last_result=result,last_error=NULL
     WHERE singleton;
    RETURN jsonb_build_object('status','completed','reason',reason,'game_date',gd,'result',result);
  EXCEPTION WHEN OTHERS THEN
    UPDATE private.ppm_youth_allocation_worker_state_v1 SET last_error=SQLERRM WHERE singleton;
    RETURN jsonb_build_object('status','failed','reason',reason,'error',SQLERRM);
  END;
END;
$worker$;
REVOKE ALL ON FUNCTION private.ppm_youth_allocation_worker_v1() FROM PUBLIC, anon, authenticated;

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
  -- Direct runtime callers must respect the same lock as allocation.
  if not pg_try_advisory_xact_lock(hashtext('ppm_youth_allocation_worker_v1')::bigint) then
    return jsonb_build_object('status','deferred_allocation_busy','game_timestamp',now_game,'stages_processed',0,'races_completed',0);
  end if;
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
    v_youth_allocation_result := jsonb_build_object('status','deferred_to_worker','game_date',public.get_current_game_date_date());
    -- Lineup, runtime and health run ONLY under the same nonblocking lock.
    -- If busy, defer youth work, never the main clock; the next tick retries due stages.
    if pg_try_advisory_xact_lock(hashtext('ppm_youth_allocation_worker_v1')::bigint) then
      perform private.fill_due_youth_lineups_v1(public.get_current_game_date_date());
      v_timings := v_timings || jsonb_build_object('youth_allocation', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));
      v_measure_start := clock_timestamp();
      select public.process_due_youth_race_runtime_v2(public.get_current_game_timestamp()::timestamp without time zone)
        into v_youth_race_runtime_result;
      v_timings := v_timings || jsonb_build_object('youth_runtime', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));
      v_measure_start := clock_timestamp();
      select public.monitor_youth_competition_health_v1() into v_youth_health_result;
      v_timings := v_timings || jsonb_build_object('youth_health', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));
    else
      v_youth_race_runtime_result := jsonb_build_object('status','deferred_allocation_busy');
      v_youth_health_result := jsonb_build_object('status','deferred_allocation_busy');
      v_timings := v_timings || jsonb_build_object('youth_allocation',0,'youth_runtime',0,'youth_health',0);
    end if;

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

  allocations:=jsonb_build_object('status','deferred_to_worker','game_date',p_game_date);
  if pg_try_advisory_xact_lock(hashtext('ppm_youth_allocation_worker_v1')::bigint) then
    perform private.fill_due_youth_lineups_v1(public.get_current_game_date_date());
    runtime_result:=public.process_due_youth_race_runtime_v2(public.get_current_game_timestamp()::timestamp without time zone);
  else
    runtime_result:=jsonb_build_object('status','deferred_allocation_busy');
  end if;

  return jsonb_build_object(
    'game_date',p_game_date,
    'team_allocations',allocations,
    'race_runtime',runtime_result,
    'results_only',true,
    'replay_available',false
  );
end;
$function$;
DO $cron_guard$ BEGIN IF EXISTS(SELECT 1 FROM cron.job WHERE jobname='ppm-youth-allocation-worker-v1') THEN RAISE EXCEPTION 'Cron name already exists'; END IF; END $cron_guard$;
SELECT cron.schedule('ppm-youth-allocation-worker-v1','1-59/2 * * * *', $job$SET statement_timeout='120s'; SET lock_timeout='3s'; SELECT private.ppm_youth_allocation_worker_v1();$job$);
COMMIT;

