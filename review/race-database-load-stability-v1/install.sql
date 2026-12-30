BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='90s';
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('public.universal_race_calculation_guard_v1()'::regprocedure)) IS DISTINCT FROM '6b109c739afce5a91f542c593182b3f8' THEN RAISE EXCEPTION 'Source drift: universal_race_calculation_guard_v1'; END IF;
  IF md5(pg_get_functiondef('public.race_engine_due_stage_watchdog_run_v1()'::regprocedure)) IS DISTINCT FROM '6e18c139ad72e5bf46a7fd509037987d' THEN RAISE EXCEPTION 'Source drift: race_engine_due_stage_watchdog_run_v1'; END IF;
  IF md5(pg_get_functiondef('public.process_due_race_results_summary_notifications_v1()'::regprocedure)) IS DISTINCT FROM '8638c40af45a117a53e29754368fbdae' THEN RAISE EXCEPTION 'Source drift: process_due_race_results_summary_notifications_v1'; END IF;
  IF md5(pg_get_functiondef('public.race_stage_planned_start_game_at_v1(uuid)'::regprocedure)) IS DISTINCT FROM 'e7bb575b3519115296f614b65bbce047' THEN RAISE EXCEPTION 'Source drift: race_stage_planned_start_game_at_v1'; END IF;
  IF NOT EXISTS (SELECT 1 FROM cron.job WHERE jobid=60 AND active AND schedule='*/15 * * * *' AND trim(command)='select public.race_engine_due_stage_watchdog_run_v1();') THEN RAISE EXCEPTION 'Watchdog schedule drift'; END IF;
END $preflight$;
CREATE TABLE private.ppm_race_notification_processed_v1 (
  simulation_run_id uuid PRIMARY KEY REFERENCES public.race_stage_simulation_runs(id) ON DELETE CASCADE
);
REVOKE ALL ON private.ppm_race_notification_processed_v1 FROM PUBLIC, anon, authenticated;
CREATE TABLE private.ppm_race_watchdog_gate_v1 (
  singleton boolean PRIMARY KEY CHECK(singleton),
  last_game_at timestamp without time zone NOT NULL,
  completed_at timestamptz NOT NULL,
  result jsonb NOT NULL
);
REVOKE ALL ON private.ppm_race_watchdog_gate_v1 FROM PUBLIC, anon, authenticated;
-- One bounded historical pass; existing published markers are preserved, not modified.
INSERT INTO private.ppm_race_notification_processed_v1(simulation_run_id)
SELECT sr.id FROM public.race_stage_simulation_runs sr
JOIN public.race_stage_automation_state a ON a.stage_id=sr.stage_id AND a.simulation_run_id=sr.id
WHERE sr.status='completed' AND a.last_status='published' AND a.last_published_at IS NOT NULL
AND coalesce(sr.result_summary_json,'{}'::jsonb) ? 'results_summary_notification_processed_at'
ON CONFLICT DO NOTHING;
CREATE FUNCTION private.ppm_race_watchdog_deduplicated_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $body$
DECLARE v_game_at timestamp without time zone; v_result jsonb;
BEGIN
  -- Same transaction lock for both scheduled entrypoints; no independent lineup writes.
  PERFORM pg_advisory_xact_lock(hashtext('ppm_race_watchdog_deduplicated_v1')::bigint);
  v_game_at := public.get_current_game_timestamp()::timestamp without time zone;
  SELECT result INTO v_result FROM private.ppm_race_watchdog_gate_v1
  WHERE singleton AND last_game_at=v_game_at AND completed_at>clock_timestamp()-interval '45 seconds';
  IF FOUND THEN RETURN v_result || jsonb_build_object('deduplicated',true); END IF;
  v_result := public.race_engine_due_stage_watchdog_run_v1();
  IF v_result->>'status'='completed' THEN
    INSERT INTO private.ppm_race_watchdog_gate_v1(singleton,last_game_at,completed_at,result)
    VALUES(true,v_game_at,clock_timestamp(),v_result)
    ON CONFLICT(singleton) DO UPDATE SET last_game_at=excluded.last_game_at,
      completed_at=excluded.completed_at,result=excluded.result;
  END IF;
  RETURN v_result;
END $body$;
REVOKE ALL ON FUNCTION private.ppm_race_watchdog_deduplicated_v1() FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.race_engine_due_stage_watchdog_run_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_now timestamp without time zone := public.get_current_game_timestamp()::timestamp without time zone;
  v_control public.race_engine_runtime_control_v1%rowtype;
  v_stage record;
  v_before jsonb; 
  v_lineup_result jsonb;
  v_after jsonb;
  v_repair jsonb;
  v_consistency jsonb;
  v_team_finalize jsonb;
  v_captain_finalize jsonb;
  v_ready boolean;
  v_checked integer := 0;
  v_repaired integer := 0;
  v_blocked integer := 0;
begin
  select * into v_control from public.race_engine_runtime_control_v1 where singleton_id=true;
  if not found or not coalesce(v_control.typescript_lifecycle_enabled,false) then
    return jsonb_build_object('status','disabled');
  end if;

  /* First make sure all globally due rider deadlines have been processed. */
  begin
    v_lineup_result := public.process_due_race_startlist_deadlines_v1();
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(coalesce(v_lineup_result->'failed','[]'::jsonb)) f WHERE NOT coalesce((f->'result'->>'retry_pending')::boolean,false)) THEN
      RAISE WARNING 'Automatic race lineup technical failures: %', (SELECT jsonb_agg(f) FROM jsonb_array_elements(v_lineup_result->'failed') f WHERE NOT coalesce((f->'result'->>'retry_pending')::boolean,false));
    END IF;
  exception when others then
    RAISE WARNING 'Automatic race lineup scheduler exception [%]: %', SQLSTATE, SQLERRM;
  end;

  for v_stage in
    with raw_candidates as materialized (
      select s.id as stage_id, s.race_id, r.name as race_name, s.stage_number,
             s.stage_date::date as start_date,
             coalesce(r.planned_start_hour_number,s.planned_start_hour_number) as start_hour,
             coalesce(r.planned_start_minute,s.planned_start_minute,0) as start_minute,
             case when coalesce(r.planned_start_hour_number,s.planned_start_hour_number) is null then
               coalesce(nullif(r.planned_start_time_label,''),nullif(s.planned_start_time_label,''),nullif(to_jsonb(s)->>'start_time_label',''))
             end as start_label
      from public.race_stages s
      join public.races r on r.id=s.race_id
      where not coalesce(s.weather_cancelled,false)
        
        -- Broad date bounds include timezone rollover; exact original timestamps are checked below.
        and s.stage_date >= (v_control.typescript_activation_game_at)::date - 1
        and s.stage_date <= (v_now + make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3)))::date + 1
        and not exists (select 1 from public.race_stage_authoritative_runs a where a.stage_id=s.id)
    ), parsed_candidates as materialized (
      select rc.*,
        case when start_hour is not null then start_hour
             when start_label ~ '^[0-2][0-9]:[0-5][0-9]$' then split_part(start_label,':',1)::integer end as effective_hour,
        case when start_hour is not null then start_minute
             when start_label ~ '^[0-2][0-9]:[0-5][0-9]$' then split_part(start_label,':',2)::integer end as effective_minute
      from raw_candidates rc
    ), candidates as materialized (
      select stage_id,race_id,race_name,stage_number,
        case when start_date is not null and effective_hour between 0 and 23 and effective_minute between 0 and 59 then
          make_timestamptz(extract(year from start_date)::integer,extract(month from start_date)::integer,
            extract(day from start_date)::integer,effective_hour,effective_minute,0,'UTC')::timestamp without time zone
        end as stage_start_game_at
      from parsed_candidates
    ), due as materialized (
      select c.*, c.stage_start_game_at - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3)) as calculation_due_game_at
      from candidates c
      where c.stage_start_game_at is not null
        and c.stage_start_game_at >= v_control.typescript_activation_game_at
    )
    select d.* from due d
    where d.calculation_due_game_at <= v_now
      and not exists (
        select 1 from public.race_stage_simulation_runs sr
        where sr.stage_id=d.stage_id
          and sr.engine_version='race_engine_ts_v1'
          and sr.simulation_mode='deterministic_road_race_v1'
          and sr.status in ('running','completed')
          and coalesce(sr.result_summary_json->>'calculation_contract','') in ('phase11b_claim_pending_v1','universal_phase11b_calculated_hidden_v1')
      )
    order by case when d.stage_start_game_at <= v_now then 0 else 1 end,
      d.stage_start_game_at,d.race_id,d.stage_number
    limit 200
  loop
    v_checked := v_checked + 1;
    v_before := public.race_startlist_engine_readiness_v1(v_stage.race_id);
    v_after := v_before;
    v_repair := '{}'::jsonb;
    v_consistency := '{}'::jsonb;
    v_team_finalize := '{}'::jsonb;
    v_captain_finalize := '{}'::jsonb;

    if not coalesce((v_after->>'ready')::boolean,false) then
      begin
        v_repair := public.race_startlist_engine_self_heal_v1(v_stage.race_id);
      exception when others then
        v_repair := jsonb_build_object('status','error','sqlstate',sqlstate,'message',sqlerrm);
      end;
      v_after := public.race_startlist_engine_readiness_v1(v_stage.race_id);
    end if;

    /* Stronger canonical repair once a stage is due and ordinary self-heal was insufficient. */
    if not coalesce((v_after->>'ready')::boolean,false) then
      begin
        v_consistency := public.repair_race_startlist_consistency_v1(v_stage.race_id);
      exception when others then
        v_consistency := jsonb_build_object('status','error','sqlstate',sqlstate,'message',sqlerrm);
      end;

      if coalesce(v_after->>'reason','')='team_list_not_finalized' then
        begin
          v_team_finalize := public.finalize_race_team_list_announcement_v1(v_stage.race_id);
        exception when others then
          v_team_finalize := jsonb_build_object('status','error','sqlstate',sqlstate,'message',sqlerrm);
        end;
      end if;

      begin
        v_captain_finalize := public.finalize_race_startlist_captains_v1(v_stage.race_id);
      exception when others then
        v_captain_finalize := jsonb_build_object('status','error','sqlstate',sqlstate,'message',sqlerrm);
      end;

      v_after := public.race_startlist_engine_readiness_v1(v_stage.race_id);
    end if;

    v_ready := coalesce((v_after->>'ready')::boolean,false);
    if v_ready and not coalesce((v_before->>'ready')::boolean,false) then
      v_repaired := v_repaired + 1;
    end if;
    if not v_ready then
      v_blocked := v_blocked + 1;
    end if;

    insert into public.race_engine_due_stage_watchdog_v1(
      stage_id,race_id,stage_start_game_at,calculation_due_game_at,last_checked_game_at,
      ready,reason,readiness,repair_result,first_blocked_at,last_blocked_at,blocked_check_count,updated_at
    ) values (
      v_stage.stage_id,v_stage.race_id,v_stage.stage_start_game_at,v_stage.calculation_due_game_at,v_now,
      v_ready,coalesce(v_after->>'reason','unknown'),v_after,
      jsonb_build_object('self_heal',v_repair,'consistency',v_consistency,'team_finalize',v_team_finalize,'captain_finalize',v_captain_finalize),
      case when v_ready then null else now() end,
      case when v_ready then null else now() end,
      case when v_ready then 0 else 1 end,
      now()
    )
    on conflict(stage_id) do update set
      race_id=excluded.race_id,
      stage_start_game_at=excluded.stage_start_game_at,
      calculation_due_game_at=excluded.calculation_due_game_at,
      last_checked_game_at=excluded.last_checked_game_at,
      ready=excluded.ready,
      reason=excluded.reason,
      readiness=excluded.readiness,
      repair_result=excluded.repair_result,
      first_blocked_at=case
        when excluded.ready then public.race_engine_due_stage_watchdog_v1.first_blocked_at
        else coalesce(public.race_engine_due_stage_watchdog_v1.first_blocked_at, now())
      end,
      last_blocked_at=case when excluded.ready then public.race_engine_due_stage_watchdog_v1.last_blocked_at else now() end,
      blocked_check_count=case when excluded.ready then public.race_engine_due_stage_watchdog_v1.blocked_check_count else public.race_engine_due_stage_watchdog_v1.blocked_check_count+1 end,
      updated_at=now();
  end loop;

  return jsonb_build_object(
    'status','completed',
    'current_game_at',v_now,
    'checked',v_checked,
    'repaired',v_repaired,
    'blocked',v_blocked
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.universal_race_calculation_guard_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_game_now timestamp without time zone := public.get_current_game_timestamp()::timestamp without time zone;
  v_control public.race_engine_runtime_control_v1%rowtype;
  v_stage record;
  v_latest record;
  v_checked integer := 0;
  v_healthy integer := 0;
  v_recovery_needed integer := 0;
  v_runner_kicks integer := 0;
  v_pass1_kicks integer := 0;
  v_pass2_kicks integer := 0;
  v_survival jsonb := '{}'::jsonb;
  v_secret text;
begin
  if not pg_try_advisory_xact_lock(hashtext('universal_race_calculation_guard_v1')::bigint) then
    return jsonb_build_object('status','already_running');
  end if;

  select * into v_control
  from public.race_engine_runtime_control_v1
  where singleton_id = true;

  if not found or not coalesce(v_control.typescript_lifecycle_enabled,false) then
    return jsonb_build_object('status','disabled');
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name='universal_race_worker_secret_v1'
  limit 1;

  begin
    perform private.ppm_race_watchdog_deduplicated_v1();
  exception when others then
    null;
  end;

  begin
    v_survival := public.universal_race_stage_survival_recover_v1();
  exception when others then
    v_survival := jsonb_build_object('status','error','message',sqlerrm);
  end;

  for v_stage in
    with raw_candidates as materialized (
      select s.id as stage_id, s.race_id, r.name as race_name, s.stage_number,
             s.stage_date::date as start_date,
             coalesce(r.planned_start_hour_number,s.planned_start_hour_number) as start_hour,
             coalesce(r.planned_start_minute,s.planned_start_minute,0) as start_minute,
             case when coalesce(r.planned_start_hour_number,s.planned_start_hour_number) is null then
               coalesce(nullif(r.planned_start_time_label,''),nullif(s.planned_start_time_label,''),nullif(to_jsonb(s)->>'start_time_label',''))
             end as start_label
      from public.race_stages s
      join public.races r on r.id=s.race_id
      where not coalesce(s.weather_cancelled,false)
        and coalesce(s.stage_format,'road_race')='road_race'
        -- Broad date bounds include timezone rollover; exact original timestamps are checked below.
        and s.stage_date >= (greatest(v_control.typescript_activation_game_at::timestamp without time zone, v_game_now - interval '30 minutes'))::date - 1
        and s.stage_date <= (v_game_now + make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3)) - interval '15 minutes')::date + 1
        and not exists (select 1 from public.race_stage_authoritative_runs a where a.stage_id=s.id)
    ), parsed_candidates as materialized (
      select rc.*,
        case when start_hour is not null then start_hour
             when start_label ~ '^[0-2][0-9]:[0-5][0-9]$' then split_part(start_label,':',1)::integer end as effective_hour,
        case when start_hour is not null then start_minute
             when start_label ~ '^[0-2][0-9]:[0-5][0-9]$' then split_part(start_label,':',2)::integer end as effective_minute
      from raw_candidates rc
    ), candidates as materialized (
      select stage_id,race_id,race_name,stage_number,
        case when start_date is not null and effective_hour between 0 and 23 and effective_minute between 0 and 59 then
          make_timestamptz(extract(year from start_date)::integer,extract(month from start_date)::integer,
            extract(day from start_date)::integer,effective_hour,effective_minute,0,'UTC')::timestamp without time zone
        end as stage_start_game_at
      from parsed_candidates
    ), due as materialized (
      select c.*, c.stage_start_game_at - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3)) as calculation_due_game_at
      from candidates c
      where c.stage_start_game_at is not null
        and c.stage_start_game_at >= v_control.typescript_activation_game_at
    )
    select d.* from due d
    where d.calculation_due_game_at + interval '15 minutes' <= v_game_now
      and d.stage_start_game_at + interval '30 minutes' >= v_game_now
    order by d.calculation_due_game_at,d.stage_id
    limit 100
  loop
    v_checked := v_checked + 1;

    select sr.id, sr.status, sr.updated_at, sr.started_at, sr.created_at,
           coalesce(sr.result_summary_json->>'calculation_contract','') as calculation_contract,
           coalesce(sr.result_summary_json->>'survival_phase','') as survival_phase,
           coalesce(sr.result_summary_json->>'pass2_scenario_mode','') as pass2_scenario_mode
    into v_latest
    from public.race_stage_simulation_runs sr
    where sr.stage_id=v_stage.stage_id
    order by sr.created_at desc, sr.id
    limit 1;

    if exists (
      select 1
      from public.race_stage_automation_state a
      where a.stage_id=v_stage.stage_id
        and (
          a.last_status in ('calculated_hidden','replay_live','published','completed')
          or coalesce((a.details->>'manifest_ready')::boolean,false)
        )
    ) then
      v_healthy := v_healthy + 1;
      continue;
    end if;

    -- Quarantine exclusion v1
    if exists (select 1 from public.race_stage_calculation_quarantine_v1 q where q.stage_id = v_stage.stage_id) then
      continue;
    end if;

    v_recovery_needed := v_recovery_needed + 1;

    perform net.http_post(
      url := 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/universal-race-stage-runner',
      headers := jsonb_build_object(
        'Content-Type','application/json',
        'x-universal-race-worker-secret',v_secret
      ),
      body := '{"action":"tick"}'::jsonb,
      timeout_milliseconds := 30000
    );
    v_runner_kicks := v_runner_kicks + 1;

    if v_latest.id is not null and (
      v_latest.status='failed'
      or v_latest.survival_phase in (
        'pass1_pending','pass1_resume_claimed','pass1_payload_loading',
        'pass1_started','pass1_resume_failed','pass1_ready_no_scenario'
      )
    ) then
      perform net.http_post(
        url := 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/universal-race-stage-pass1-resume',
        headers := jsonb_build_object(
          'Content-Type','application/json',
          'x-universal-race-worker-secret',v_secret
        ),
        body := '{"action":"tick"}'::jsonb,
        timeout_milliseconds := 30000
      );
      v_pass1_kicks := v_pass1_kicks + 1;
    end if;

    if v_latest.id is not null then
      perform net.http_post(
        url := 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/universal-race-stage-pass2-resume',
        headers := jsonb_build_object(
          'Content-Type','application/json',
          'x-universal-race-worker-secret',v_secret
        ),
        body := '{"action":"tick"}'::jsonb,
        timeout_milliseconds := 30000
      );
      v_pass2_kicks := v_pass2_kicks + 1;

      insert into public.race_engine_calculation_survival_audit_v1(
        stage_id,race_id,simulation_run_id,action,reason,details
      )
      values (
        v_stage.stage_id,
        v_stage.race_id,
        v_latest.id,
        'deadline_guard_recovery_kick',
        'calculation_not_ready_15_game_minutes_after_due_time',
        jsonb_build_object(
          'race_name',v_stage.race_name,
          'stage_number',v_stage.stage_number,
          'calculation_due_game_at',v_stage.calculation_due_game_at,
          'current_game_at',v_game_now,
          'run_status',v_latest.status,
          'survival_phase',v_latest.survival_phase,
          'calculation_contract',v_latest.calculation_contract,
          'pass2_scenario_mode',v_latest.pass2_scenario_mode
        )
      );
    end if;
  end loop;

  return jsonb_build_object(
    'status','completed',
    'current_game_at',v_game_now,
    'checked',v_checked,
    'healthy',v_healthy,
    'recovery_needed',v_recovery_needed,
    'runner_kicks',v_runner_kicks,
    'pass1_kicks',v_pass1_kicks,
    'pass2_kicks',v_pass2_kicks,
    'survival_recovery',v_survival,
    'model_version','universal_race_calculation_guard_v1'
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_due_race_results_summary_notifications_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_run record;
  v_result jsonb;
  v_processed_count integer := 0;
  v_created_recipient_count integer := 0;
begin
  for v_run in
    select
      simulation_run.id as simulation_run_id
    from public.race_stage_simulation_runs simulation_run
    join public.race_stage_automation_state automation_state
      on automation_state.stage_id = simulation_run.stage_id
     and automation_state.simulation_run_id = simulation_run.id
    where simulation_run.status = 'completed'
      and automation_state.last_status = 'published'
      and automation_state.last_published_at is not null
      and not exists (
        select 1 from private.ppm_race_notification_processed_v1 p
        where p.simulation_run_id=simulation_run.id
      )
    order by automation_state.last_published_at, simulation_run.id
    limit 3
    for update of simulation_run skip locked
  loop
    -- Recheck the authoritative legacy marker only on the locked selected row.
    if exists (
      select 1 from public.race_stage_simulation_runs sr
      where sr.id=v_run.simulation_run_id
        and coalesce(sr.result_summary_json,'{}'::jsonb) ? 'results_summary_notification_processed_at'
    ) then
      insert into private.ppm_race_notification_processed_v1(simulation_run_id)
      values(v_run.simulation_run_id) on conflict do nothing;
      continue;
    end if;
    v_result := public.race_engine_create_results_summary_notifications_v1(
      v_run.simulation_run_id
    );

    update public.race_stage_simulation_runs
    set result_summary_json =
      jsonb_set(
        coalesce(result_summary_json, '{}'::jsonb),
        '{results_summary_notification_processed_at}',
        to_jsonb(now()),
        true
      ) || jsonb_build_object(
        'results_summary_notification_model', 'personalized_race_results_notification_v2'
      ),
      updated_at = now()
    where id = v_run.simulation_run_id;

    insert into private.ppm_race_notification_processed_v1(simulation_run_id)
    values(v_run.simulation_run_id) on conflict do nothing;
    v_processed_count := v_processed_count + 1;
    v_created_recipient_count := v_created_recipient_count +
      coalesce((v_result->>'created_personalized_notification_count')::integer, 0);
  end loop;

  return jsonb_build_object(
    'status', 'completed',
    'processed_run_count', v_processed_count,
    'created_personalized_notification_count', v_created_recipient_count,
    'processed_at', now(),
    'eligibility_rule', 'published_authoritative_stage_only_v2',
    'schedule_target', 'every_5_minutes'
  );
end;
$function$;

SELECT cron.alter_job(60,command:='select private.ppm_race_watchdog_deduplicated_v1();');
COMMIT;


