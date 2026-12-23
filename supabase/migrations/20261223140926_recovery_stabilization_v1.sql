-- Migration candidate only. Compare against target definitions before deployment.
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
    perform public.race_engine_due_stage_watchdog_run_v1();
  exception when others then
    null;
  end;

  begin
    v_survival := public.universal_race_stage_survival_recover_v1();
  exception when others then
    v_survival := jsonb_build_object('status','error','message',sqlerrm);
  end;

  for v_stage in
    select
      s.id as stage_id,
      s.race_id,
      r.name as race_name,
      s.stage_number,
      public.race_stage_planned_start_game_at_v1(s.id)::timestamp without time zone as stage_start_game_at,
      public.race_stage_planned_start_game_at_v1(s.id)::timestamp without time zone
        - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3)) as calculation_due_game_at
    from public.race_stages s
    join public.races r on r.id=s.race_id
    where coalesce(s.stage_format,'road_race')='road_race'
      and not coalesce(s.weather_cancelled,false)
      and public.race_stage_planned_start_game_at_v1(s.id) is not null
      and public.race_stage_planned_start_game_at_v1(s.id)::timestamp without time zone
            >= v_control.typescript_activation_game_at
      and public.race_stage_planned_start_game_at_v1(s.id)::timestamp without time zone
            - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3))
            + interval '15 minutes' <= v_game_now
      and public.race_stage_planned_start_game_at_v1(s.id)::timestamp without time zone
            + interval '30 minutes' >= v_game_now
      and not exists (
        select 1 from public.race_stage_authoritative_runs a
        where a.stage_id=s.id
      )
    order by calculation_due_game_at, s.id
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
$function$
;


CREATE OR REPLACE FUNCTION public.universal_race_stage_claim_calculation_v1(p_stage_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_stage record;
  v_previous_stage_id uuid;
  v_control public.race_engine_runtime_control_v1%rowtype;
  v_existing_run public.race_stage_simulation_runs%rowtype;
  v_current_game_at timestamp without time zone;
  v_stage_start_game_at timestamp without time zone;
  v_calculation_due_game_at timestamp without time zone;
  v_run_id uuid;
  v_payload jsonb;
  v_startlist_readiness jsonb;
  v_startlist_reconciliation jsonb;
  v_sporting_readiness jsonb;
  v_sporting_reconciliation jsonb;
begin
  if p_stage_id is null then return jsonb_build_object('status','blocked','reason','stage_id_required'); end if;
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||p_stage_id::text,0));


    -- Permanent checkpoint ownership protection v1.
    IF NOT EXISTS (
        SELECT 1
        FROM public.race_stage_authoritative_runs
        WHERE stage_id = p_stage_id
    ) THEN

        IF EXISTS (
            SELECT 1
            FROM public.race_stage_calculation_quarantine_v1
            WHERE stage_id = p_stage_id
        ) THEN
            RETURN jsonb_build_object(
                'status', 'blocked',
                'reason', 'stage_quarantined',
                'stage_id', p_stage_id
            );
        END IF;

        IF EXISTS (
            SELECT 1
            FROM public.race_stage_safe_calculation_v1 sf
            LEFT JOIN public.race_stage_simulation_runs sr
                ON sr.id = sf.simulation_run_id
            LEFT JOIN public.race_stage_automation_state a
                ON a.stage_id = sf.stage_id
            WHERE sf.stage_id = p_stage_id
              AND (
                  sf.step > 0
                  OR sf.status IN ('pending', 'running')
              )
              AND (
                  sr.status IS DISTINCT FROM 'running'
                  OR a.simulation_run_id
                     IS DISTINCT FROM sf.simulation_run_id
                  OR sf.status = 'failed'
              )
        ) THEN
            RETURN jsonb_build_object(
                'status', 'blocked',
                'reason', 'protected_checkpoint_recovery_required',
                'stage_id', p_stage_id
            );
        END IF;

    END IF;



  select * into v_control from public.race_engine_runtime_control_v1 where singleton_id=true;
  if not found or v_control.active_engine<>'typescript_v1' or not v_control.typescript_execution_enabled or v_control.legacy_execution_enabled
     or not coalesce(v_control.typescript_lifecycle_enabled,false) then
    return jsonb_build_object('status','disabled','reason','phase11b_lifecycle_not_enabled');
  end if;
  if v_control.typescript_activation_game_at is null then return jsonb_build_object('status','disabled','reason','production_activation_game_boundary_missing'); end if;

  select stage.id,stage.race_id,stage.stage_number,stage.stage_date,stage.planned_start_hour_number,stage.planned_start_minute,
    lower(coalesce(stage.stage_format,'road_race')) as stage_format,coalesce(stage.weather_cancelled,false) as weather_cancelled
  into v_stage from public.race_stages stage where stage.id=p_stage_id;
  if not found then return jsonb_build_object('status','blocked','reason','stage_not_found','stage_id',p_stage_id); end if;
  if v_stage.weather_cancelled then return jsonb_build_object('status','skipped','reason','weather_cancelled','stage_id',p_stage_id); end if;

  v_stage_start_game_at := v_stage.stage_date::timestamp + make_interval(hours=>coalesce(v_stage.planned_start_hour_number,12),mins=>coalesce(v_stage.planned_start_minute,0));
  v_calculation_due_game_at := v_stage_start_game_at - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3));
  select public.get_current_game_timestamp()::timestamp without time zone into v_current_game_at;
  if v_stage_start_game_at<v_control.typescript_activation_game_at then
    return jsonb_build_object('status','blocked','reason','before_phase11b_activation_boundary','stage_id',p_stage_id,'stage_start_game_at',v_stage_start_game_at,'activation_game_at',v_control.typescript_activation_game_at);
  end if;
  if v_current_game_at<v_calculation_due_game_at then
    return jsonb_build_object('status','not_due','stage_id',p_stage_id,'current_game_at',v_current_game_at,'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at);
  end if;

  v_sporting_readiness := public.race_stage_sporting_point_profile_readiness_v1(p_stage_id);
  if not coalesce((v_sporting_readiness->>'ready')::boolean,false) then
    v_sporting_reconciliation := public.reconcile_unprocessed_stage_sporting_points_v1(p_stage_id);
    v_sporting_readiness := public.race_stage_sporting_point_profile_readiness_v1(p_stage_id);
    if not coalesce((v_sporting_readiness->>'ready')::boolean,false) then
      return jsonb_build_object('status','blocked','reason','stage_sporting_points_not_engine_ready','stage_id',p_stage_id,'race_id',v_stage.race_id,
        'sporting_point_readiness',v_sporting_readiness,'sporting_point_reconciliation',v_sporting_reconciliation);
    end if;
  else
    v_sporting_reconciliation := jsonb_build_object('status','not_needed','stage_id',p_stage_id);
  end if;

  v_startlist_readiness := public.race_startlist_engine_readiness_v1(v_stage.race_id);
  if not coalesce((v_startlist_readiness->>'ready')::boolean,false) then
    return jsonb_build_object('status','blocked','reason','race_startlist_not_engine_ready','stage_id',p_stage_id,'race_id',v_stage.race_id,'startlist_readiness',v_startlist_readiness);
  end if;
  v_startlist_reconciliation := public.reconcile_race_startlist_engine_readiness_v1(v_stage.race_id);

  select previous.id into v_previous_stage_id from public.race_stages previous
  where previous.race_id=v_stage.race_id and previous.stage_number<v_stage.stage_number and not coalesce(previous.weather_cancelled,false)
  order by previous.stage_number desc limit 1;
  if v_previous_stage_id is not null and not exists(
    select 1 from public.race_stage_authoritative_runs authority
    join public.race_stage_simulation_runs previous_run on previous_run.id=authority.simulation_run_id
    where authority.stage_id=v_previous_stage_id and authority.engine_version='race_engine_ts_v1'
      and authority.simulation_mode='deterministic_road_race_v1' and previous_run.status='completed'
  ) then
    return jsonb_build_object('status','blocked','reason','previous_stage_not_published','stage_id',p_stage_id,'previous_stage_id',v_previous_stage_id);
  end if;

  select run.* into v_existing_run from public.race_stage_simulation_runs run
  where run.stage_id=p_stage_id and run.engine_version='race_engine_ts_v1' and run.simulation_mode='deterministic_road_race_v1'
    and run.status in ('running','completed') and coalesce(run.result_summary_json->>'calculation_contract','') in ('phase11b_claim_pending_v1','universal_phase11b_calculated_hidden_v1')
  order by run.updated_at desc,run.created_at desc,run.id desc limit 1;
  if found then
    return jsonb_build_object('status',case when coalesce(v_existing_run.result_summary_json->>'calculation_contract','')='universal_phase11b_calculated_hidden_v1' then 'already_calculated' else 'already_claimed' end,
      'stage_id',p_stage_id,'simulation_run_id',v_existing_run.id,'run_status',v_existing_run.status);
  end if;

  perform set_config('app.race_engine_writer_family','typescript',true);
  insert into public.race_stage_simulation_runs(race_id,stage_id,status,engine_version,simulation_mode,started_at,input_snapshot_json,result_summary_json)
  values(v_stage.race_id,p_stage_id,'running','race_engine_ts_v1','deterministic_road_race_v1',clock_timestamp(),'{}'::jsonb,
    jsonb_build_object('calculation_contract','phase11b_claim_pending_v1','calculation_status','claimed','claimed_at_real',clock_timestamp(),
      'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,'official_outputs_persisted',false,
      'phase11_persistence_applied',false,'results_published',false,'verification_only',false,'startlist_readiness',v_startlist_readiness,
      'startlist_reconciliation',v_startlist_reconciliation,'sporting_point_readiness',v_sporting_readiness,'sporting_point_reconciliation',v_sporting_reconciliation))
  returning id into v_run_id;

  insert into public.race_stage_automation_state(stage_id,race_id,scheduled_game_at,last_status,simulation_run_id,attempt_count,last_checked_at,last_started_at,last_error,details,updated_at)
  values(p_stage_id,v_stage.race_id,v_stage_start_game_at,'calculating',v_run_id,1,clock_timestamp(),clock_timestamp(),null,
    jsonb_build_object('contract','phase11b_universal_production_lifecycle_v1','calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,
      'replay_duration_real_seconds',coalesce(v_control.typescript_replay_duration_real_seconds,900),'worker_version','netlify_phase11b_v1','verification_only',false,
      'startlist_readiness_model','snapshot_invariants_v1','sporting_point_readiness_model','profile_catalogue_counts_v1'),clock_timestamp())
  on conflict(stage_id) do update set race_id=excluded.race_id,scheduled_game_at=excluded.scheduled_game_at,last_status=excluded.last_status,
    simulation_run_id=excluded.simulation_run_id,attempt_count=public.race_stage_automation_state.attempt_count+1,last_checked_at=excluded.last_checked_at,
    last_started_at=excluded.last_started_at,last_error=null,details=coalesce(public.race_stage_automation_state.details,'{}'::jsonb)||excluded.details,updated_at=excluded.updated_at;

  v_payload := public.universal_race_stage_get_calculation_payload_v1(p_stage_id);
  return jsonb_build_object('status','claimed','contract','universal_race_stage_calculation_claim_v2_phase11b','stage_id',p_stage_id,'race_id',v_stage.race_id,
    'simulation_run_id',v_run_id,'current_game_at',v_current_game_at,'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,
    'stage_format',v_stage.stage_format,'startlist_readiness',v_startlist_readiness,'sporting_point_readiness',v_sporting_readiness,
    'sporting_point_reconciliation',v_sporting_reconciliation,'payload',v_payload);
end;
$function$
;


CREATE OR REPLACE FUNCTION public.universal_race_stage_claim_calculation_v2_impl(p_stage_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_stage record;
  v_previous_stage_id uuid;
  v_control public.race_engine_runtime_control_v1%rowtype;
  v_existing_run public.race_stage_simulation_runs%rowtype;
  v_current_game_at timestamp without time zone;
  v_stage_start_game_at timestamp without time zone;
  v_calculation_due_game_at timestamp without time zone;
  v_run_id uuid;
  v_startlist_readiness jsonb;
  v_startlist_reconciliation jsonb;
  v_sporting_readiness jsonb;
  v_sporting_reconciliation jsonb;
begin
  if p_stage_id is null then return jsonb_build_object('status','blocked','reason','stage_id_required'); end if;
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||p_stage_id::text,0));


    -- Permanent checkpoint ownership protection v1.
    IF NOT EXISTS (
        SELECT 1
        FROM public.race_stage_authoritative_runs
        WHERE stage_id = p_stage_id
    ) THEN

        IF EXISTS (
            SELECT 1
            FROM public.race_stage_calculation_quarantine_v1
            WHERE stage_id = p_stage_id
        ) THEN
            RETURN jsonb_build_object(
                'status', 'blocked',
                'reason', 'stage_quarantined',
                'stage_id', p_stage_id
            );
        END IF;

        IF EXISTS (
            SELECT 1
            FROM public.race_stage_safe_calculation_v1 sf
            LEFT JOIN public.race_stage_simulation_runs sr
                ON sr.id = sf.simulation_run_id
            LEFT JOIN public.race_stage_automation_state a
                ON a.stage_id = sf.stage_id
            WHERE sf.stage_id = p_stage_id
              AND (
                  sf.step > 0
                  OR sf.status IN ('pending', 'running')
              )
              AND (
                  sr.status IS DISTINCT FROM 'running'
                  OR a.simulation_run_id
                     IS DISTINCT FROM sf.simulation_run_id
                  OR sf.status = 'failed'
              )
        ) THEN
            RETURN jsonb_build_object(
                'status', 'blocked',
                'reason', 'protected_checkpoint_recovery_required',
                'stage_id', p_stage_id
            );
        END IF;

    END IF;



  select * into v_control from public.race_engine_runtime_control_v1 where singleton_id=true;
  if not found or v_control.active_engine<>'typescript_v1' or not v_control.typescript_execution_enabled or v_control.legacy_execution_enabled
     or not coalesce(v_control.typescript_lifecycle_enabled,false) then
    return jsonb_build_object('status','disabled','reason','phase11b_lifecycle_not_enabled');
  end if;
  if v_control.typescript_activation_game_at is null then return jsonb_build_object('status','disabled','reason','production_activation_game_boundary_missing'); end if;

  select stage.id,stage.race_id,stage.stage_number,stage.stage_date,stage.planned_start_hour_number,stage.planned_start_minute,
    lower(coalesce(stage.stage_format,'road_race')) as stage_format,coalesce(stage.weather_cancelled,false) as weather_cancelled
  into v_stage from public.race_stages stage where stage.id=p_stage_id;
  if not found then return jsonb_build_object('status','blocked','reason','stage_not_found','stage_id',p_stage_id); end if;
  if v_stage.weather_cancelled then return jsonb_build_object('status','skipped','reason','weather_cancelled','stage_id',p_stage_id); end if;

  v_stage_start_game_at := public.race_stage_planned_start_game_at_v1(p_stage_id)::timestamp without time zone;
  v_calculation_due_game_at := v_stage_start_game_at - make_interval(hours=>coalesce(v_control.typescript_calculation_lead_hours,3));
  select public.get_current_game_timestamp()::timestamp without time zone into v_current_game_at;
  if v_stage_start_game_at<v_control.typescript_activation_game_at then
    return jsonb_build_object('status','blocked','reason','before_phase11b_activation_boundary','stage_id',p_stage_id,'stage_start_game_at',v_stage_start_game_at,'activation_game_at',v_control.typescript_activation_game_at);
  end if;
  if v_current_game_at<v_calculation_due_game_at then
    return jsonb_build_object('status','not_due','stage_id',p_stage_id,'current_game_at',v_current_game_at,'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at);
  end if;

  v_sporting_readiness := public.race_stage_sporting_point_profile_readiness_v1(p_stage_id);
  if not coalesce((v_sporting_readiness->>'ready')::boolean,false) then
    v_sporting_reconciliation := public.reconcile_unprocessed_stage_sporting_points_v1(p_stage_id);
    v_sporting_readiness := public.race_stage_sporting_point_profile_readiness_v1(p_stage_id);
    if not coalesce((v_sporting_readiness->>'ready')::boolean,false) then
      return jsonb_build_object('status','blocked','reason','stage_sporting_points_not_engine_ready','stage_id',p_stage_id,'race_id',v_stage.race_id,
        'sporting_point_readiness',v_sporting_readiness,'sporting_point_reconciliation',v_sporting_reconciliation);
    end if;
  else
    v_sporting_reconciliation := jsonb_build_object('status','not_needed','stage_id',p_stage_id);
  end if;

  v_startlist_readiness := public.race_startlist_engine_readiness_v1(v_stage.race_id);
  if not coalesce((v_startlist_readiness->>'ready')::boolean,false) then
    return jsonb_build_object('status','blocked','reason','race_startlist_not_engine_ready','stage_id',p_stage_id,'race_id',v_stage.race_id,'startlist_readiness',v_startlist_readiness);
  end if;
  v_startlist_reconciliation := public.reconcile_race_startlist_engine_readiness_v1(v_stage.race_id);

  select previous.id into v_previous_stage_id from public.race_stages previous
  where previous.race_id=v_stage.race_id and previous.stage_number<v_stage.stage_number and not coalesce(previous.weather_cancelled,false)
  order by previous.stage_number desc limit 1;
  if v_previous_stage_id is not null and not exists(
    select 1 from public.race_stage_authoritative_runs authority
    join public.race_stage_simulation_runs previous_run on previous_run.id=authority.simulation_run_id
    where authority.stage_id=v_previous_stage_id and authority.engine_version='race_engine_ts_v1'
      and authority.simulation_mode='deterministic_road_race_v1' and previous_run.status='completed'
  ) then
    return jsonb_build_object('status','blocked','reason','previous_stage_not_published','stage_id',p_stage_id,'previous_stage_id',v_previous_stage_id);
  end if;

  select run.* into v_existing_run from public.race_stage_simulation_runs run
  where run.stage_id=p_stage_id and run.engine_version='race_engine_ts_v1' and run.simulation_mode='deterministic_road_race_v1'
    and run.status in ('running','completed') and coalesce(run.result_summary_json->>'calculation_contract','') in ('phase11b_claim_pending_v1','universal_phase11b_calculated_hidden_v1')
  order by run.updated_at desc,run.created_at desc,run.id desc limit 1;
  if found then
    return jsonb_build_object('status',case when coalesce(v_existing_run.result_summary_json->>'calculation_contract','')='universal_phase11b_calculated_hidden_v1' then 'already_calculated' else 'already_claimed' end,
      'stage_id',p_stage_id,'simulation_run_id',v_existing_run.id,'run_status',v_existing_run.status);
  end if;

  perform set_config('app.race_engine_writer_family','typescript',true);
  insert into public.race_stage_simulation_runs(race_id,stage_id,status,engine_version,simulation_mode,started_at,input_snapshot_json,result_summary_json)
  values(v_stage.race_id,p_stage_id,'running','race_engine_ts_v1','deterministic_road_race_v1',clock_timestamp(),'{}'::jsonb,
    jsonb_build_object('calculation_contract','phase11b_claim_pending_v1','calculation_status','claimed','claimed_at_real',clock_timestamp(),
      'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,'official_outputs_persisted',false,
      'phase11_persistence_applied',false,'results_published',false,'verification_only',false,'startlist_readiness',v_startlist_readiness,
      'startlist_reconciliation',v_startlist_reconciliation,'sporting_point_readiness',v_sporting_readiness,'sporting_point_reconciliation',v_sporting_reconciliation))
  returning id into v_run_id;

  insert into public.race_stage_automation_state(stage_id,race_id,scheduled_game_at,last_status,simulation_run_id,attempt_count,last_checked_at,last_started_at,last_error,details,updated_at)
  values(p_stage_id,v_stage.race_id,v_stage_start_game_at,'calculating',v_run_id,1,clock_timestamp(),clock_timestamp(),null,
    jsonb_build_object('contract','phase11b_universal_production_lifecycle_v2_split_payload','calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,
      'replay_duration_real_seconds',coalesce(v_control.typescript_replay_duration_real_seconds,900),'worker_version','supabase_edge_phase11b_split_payload_v2','verification_only',false,
      'startlist_readiness_model','snapshot_invariants_v1','sporting_point_readiness_model','profile_catalogue_counts_v1'),clock_timestamp())
  on conflict(stage_id) do update set race_id=excluded.race_id,scheduled_game_at=excluded.scheduled_game_at,last_status=excluded.last_status,
    simulation_run_id=excluded.simulation_run_id,attempt_count=public.race_stage_automation_state.attempt_count+1,last_checked_at=excluded.last_checked_at,
    last_started_at=excluded.last_started_at,last_error=null,details=coalesce(public.race_stage_automation_state.details,'{}'::jsonb)||excluded.details,updated_at=excluded.updated_at;

  return jsonb_build_object('status','claimed','contract','universal_race_stage_calculation_claim_v3_split_payload','stage_id',p_stage_id,'race_id',v_stage.race_id,
    'simulation_run_id',v_run_id,'current_game_at',v_current_game_at,'calculation_due_game_at',v_calculation_due_game_at,'stage_start_game_at',v_stage_start_game_at,
    'stage_format',v_stage.stage_format,'startlist_readiness',v_startlist_readiness,'sporting_point_readiness',v_sporting_readiness,
    'sporting_point_reconciliation',v_sporting_reconciliation,'payload_deferred',true);
end;
$function$
;


CREATE OR REPLACE FUNCTION public.universal_race_stage_survival_recover_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_current_game_at timestamp without time zone;
  v_run record;
  v_stage_start_game_at timestamp without time zone;
  v_deadline_reached boolean;
  v_stale_after interval;
  v_age interval;
  v_absolute_age interval;
  v_phase text;
  v_recovered integer := 0;
  v_checked integer := 0;
  v_hard_expired integer := 0;
begin
  select public.get_current_game_timestamp()::timestamp without time zone
    into v_current_game_at;

  for v_run in
    select sr.id as simulation_run_id,
           sr.stage_id,
           sr.race_id,
           sr.started_at,
           CASE
               WHEN sr.result_summary_json->>'supervised_recovery_at'
                    IS NOT NULL
               THEN (
                   sr.result_summary_json->>'supervised_recovery_at'
               )::timestamptz
               ELSE NULL
           END AS supervised_recovery_at,
           sr.updated_at,
           sr.created_at,
           coalesce(nullif(sr.result_summary_json->>'survival_phase',''),'claimed') as survival_phase,
           s.stage_date,
           s.planned_start_hour_number,
           s.planned_start_minute
    from public.race_stage_simulation_runs sr
    join public.race_stages s on s.id=sr.stage_id
    where sr.engine_version='race_engine_ts_v1'
      and sr.simulation_mode='deterministic_road_race_v1'
      and sr.status='running'
      and (
        coalesce(sr.result_summary_json->>'calculation_contract','')='phase11b_claim_pending_v1'
        or (
          coalesce(sr.result_summary_json->>'calculation_contract','')=''
          and coalesce(sr.result_summary_json->>'phase11b_contract','')='universal_production_engine_v2'
          and coalesce(sr.result_summary_json->>'support_contract','')='supabase_race_calculation_survival_v1'
        )
      )
      and not exists (
        select 1 from public.race_stage_authoritative_runs a where a.stage_id=sr.stage_id
      )
    order by coalesce(sr.updated_at,sr.started_at,sr.created_at)
    limit 200
  loop
    v_checked := v_checked + 1;
    v_stage_start_game_at := v_run.stage_date::timestamp
      + make_interval(hours=>coalesce(v_run.planned_start_hour_number,12),
                      mins=>coalesce(v_run.planned_start_minute,0));
    v_deadline_reached := v_current_game_at >= v_stage_start_game_at - interval '15 minutes';
    v_phase := coalesce(nullif(v_run.survival_phase,''),'claimed');

    v_stale_after := case
      when v_phase in ('primary_engine_started','fallback_engine_started') then interval '8 minutes'
      when v_phase in ('pass1_resume_claimed','pass1_payload_loading','pass1_started',
                       'pass2_resume_claimed','pass2_payload_loading') then interval '4 minutes'
      when v_phase in ('primary_engine_finished','fallback_engine_finished','output_ready','submitting','scenario_reserved') then interval '3 minutes'
      when v_phase in ('claimed','payload_loading','payload_loaded','pass1_pending','pass1_ready_no_scenario') then interval '5 minutes'
      else interval '5 minutes'
    end;

    v_age := clock_timestamp() - coalesce(v_run.updated_at,v_run.started_at,v_run.created_at);
    -- Supervised recovery runtime protection v1.
        v_absolute_age := clock_timestamp() - coalesce(
            CASE
                WHEN v_run.supervised_recovery_at
                     BETWEEN coalesce(
                         v_run.started_at,
                         v_run.created_at
                     ) AND clock_timestamp()
                THEN v_run.supervised_recovery_at
                ELSE NULL
            END,
            v_run.started_at,
            v_run.created_at
        );

    -- Only a successfully saved checkpoint, not a claim heartbeat, extends runtime.
    if v_absolute_age < interval '30 minutes' and exists (
      select 1 from public.race_stage_safe_calculation_v1 sf
      join public.race_stage_simulation_runs sr on sr.id=sf.simulation_run_id
      where sf.stage_id=v_run.stage_id and sf.simulation_run_id=v_run.simulation_run_id
        and sf.status in ('pending','running')
        and (sr.result_summary_json->>'safe_checkpoint_progress_at')::timestamptz > clock_timestamp()-interval '3 minutes'
    ) then
      continue;
    end if;

    -- Hard wall-clock circuit breaker. Heartbeats prove liveness, not progress.
    -- A repeatedly restarted Edge worker must never be able to own the global
    -- race-calculation lane forever.
    if v_absolute_age >= interval '15 minutes' then
      perform public.universal_race_stage_fail_calculation_v1(
        v_run.stage_id,
        v_run.simulation_run_id,
        'Race calculation exceeded the hard 15-minute wall-clock runtime limit.',
        jsonb_build_object(
          'recovery_model','race_calculation_hard_runtime_guard_v1',
          'reason','hard_wall_clock_runtime_limit_exceeded',
          'survival_phase',v_phase,
          'absolute_age_seconds',extract(epoch from v_absolute_age),
          'hard_limit_seconds',900,
          'heartbeat_age_seconds',extract(epoch from v_age),
          'deadline_reached',v_deadline_reached,
          'current_game_at',v_current_game_at,
          'stage_start_game_at',v_stage_start_game_at
        )
      );

      insert into public.race_engine_calculation_survival_audit_v1(
        stage_id,race_id,simulation_run_id,action,reason,details
      ) values (
        v_run.stage_id,
        v_run.race_id,
        v_run.simulation_run_id,
        'recover_hard_runtime_limit',
        'hard_wall_clock_runtime_limit_exceeded',
        jsonb_build_object(
          'survival_phase',v_phase,
          'absolute_age_seconds',extract(epoch from v_absolute_age),
          'hard_limit_seconds',900,
          'heartbeat_age_seconds',extract(epoch from v_age),
          'deadline_reached',v_deadline_reached,
          'current_game_at',v_current_game_at,
          'stage_start_game_at',v_stage_start_game_at
        )
      );

      v_recovered := v_recovered + 1;
      v_hard_expired := v_hard_expired + 1;
      continue;
    end if;

    if v_age >= v_stale_after then
      perform public.universal_race_stage_fail_calculation_v1(
        v_run.stage_id,
        v_run.simulation_run_id,
        'Race calculation survival watchdog recovered an expired calculation lease.',
        jsonb_build_object(
          'recovery_model','race_calculation_survival_phase_aware_lease_v2',
          'reason','expired_phase_aware_calculation_lease_without_authoritative_result',
          'survival_phase',v_phase,
          'stale_age_seconds',extract(epoch from v_age),
          'stale_threshold_seconds',extract(epoch from v_stale_after),
          'deadline_reached',v_deadline_reached,
          'current_game_at',v_current_game_at,
          'stage_start_game_at',v_stage_start_game_at,
          'mandatory_ready_deadline_game_at',v_stage_start_game_at - interval '15 minutes'
        )
      );

      insert into public.race_engine_calculation_survival_audit_v1(
        stage_id,race_id,simulation_run_id,action,reason,details
      ) values (
        v_run.stage_id,
        v_run.race_id,
        v_run.simulation_run_id,
        'recover_expired_phase_lease',
        'expired_phase_aware_calculation_lease_without_authoritative_result',
        jsonb_build_object(
          'survival_phase',v_phase,
          'stale_age_seconds',extract(epoch from v_age),
          'stale_threshold_seconds',extract(epoch from v_stale_after),
          'deadline_reached',v_deadline_reached,
          'current_game_at',v_current_game_at,
          'stage_start_game_at',v_stage_start_game_at
        )
      );
      begin
        perform net.http_post(
          url := 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/universal-race-stage-pass2-resume',
          headers := jsonb_build_object(
            'Content-Type','application/json',
            'x-universal-race-worker-secret',(
              select decrypted_secret
              from vault.decrypted_secrets
              where name='universal_race_worker_secret_v1'
              limit 1
            )
          ),
          body := '{"action":"tick"}'::jsonb,
          timeout_milliseconds := 30000
        );
      exception when others then
        null;
      end;
      v_recovered := v_recovered + 1;
    end if;
  end loop;

  return jsonb_build_object(
    'status','completed',
    'current_game_at',v_current_game_at,
    'checked_running_claims',v_checked,
    'recovered_stale_claims',v_recovered,
    'hard_runtime_expirations',v_hard_expired,
    'hard_runtime_limit_seconds',900,
    'claimed_or_payload_lease_seconds',240,
    'engine_lease_seconds',480,
    'post_engine_lease_seconds',180,
    'mandatory_ready_lead_minutes',15,
    'deadline_shortening_disabled',true,
    'model_version','race_calculation_survival_phase_aware_lease_v4_hard_runtime_guard'
  );
end;
$function$
;
-- Migration candidate only. Compare against target definitions before deployment.
CREATE OR REPLACE FUNCTION private.fill_youth_race_field_v2(p_race_id uuid, p_game_date date, p_final_fill boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  r public.youth_races%rowtype;
  x record;
  current_count integer:=0;
  v_target integer:=6;
  e_id uuid;
  requested_strategy text:='balanced';
begin
  select * into r
  from public.youth_races
  where id=p_race_id
  for update;

  if r.id is null or r.status<>'scheduled' or r.race_date<=p_game_date then
    return jsonb_build_object('race_id',p_race_id,'reason','not_open');
  end if;

  v_target:=least(
    coalesce(r.team_limit,20),
    greatest(
      6,
      coalesce(
        r.target_teams,
        private.youth_race_target_teams_v10(r.id,r.competition_class)
      )
    )
  );

  select count(*)::integer
  into current_count
  from public.youth_race_entries e
  where e.race_id=r.id
    and e.status in ('entered','completed');

  if current_count>=v_target then
    return jsonb_build_object(
      'race_id',r.id,
      'teams',current_count,
      'target_teams',v_target,
      'team_limit',coalesce(r.team_limit,20),
      'target_met',true
    );
  end if;

  for x in
    select
      a.id academy_id,
      c.country_code,
      m.competition_class membership_class,
      coalesce(mc.monthly_starts,0) monthly_starts
    from public.youth_academies a
    join public.clubs c on c.id=a.club_id
    left join public.youth_academy_competition_memberships m
      on m.academy_id=a.id and m.season_number=r.season_number
    left join (
      select me.academy_id,count(*)::integer as monthly_starts,
        count(*) filter (where mr.competition_class=r.competition_class and mr.id<>r.id) as class_starts
      from public.youth_race_entries me join public.youth_races mr on mr.id=me.race_id
      where me.status in ('entered','completed') and mr.season_number=r.season_number
        and extract(month from mr.race_date)=extract(month from r.race_date)
      group by me.academy_id
    ) mc on mc.academy_id=a.id
    where a.is_active
      and a.is_ai
      and c.deleted_at is null
      -- Same class/month limits as the AI plan and final entry validation.
      and coalesce(mc.class_starts,0) < case r.competition_class when 'world' then 6 when 'continental' then 10 else 6 end
      -- Do not automatically re-enter AI teams with withdrawn entries.
      and not exists(
        select 1
        from public.youth_race_entries e
        where e.race_id=r.id
          and e.academy_id=a.id
      )
    order by
      case
        when private.youth_regional_division_for_country_v1(c.country_code)=
             private.youth_regional_division_for_country_v1(r.host_country_code)
        then 0 else 1
      end,
      case
        when private.youth_continental_division_for_country_v1(c.country_code)=
             private.youth_continental_division_for_country_v1(r.host_country_code)
        then 0 else 1
      end,
      case when m.competition_class=r.competition_class then 0 else 1 end,
      monthly_starts,
      private.youth_academy_strength_v1(a.id) desc,
      a.id
  loop
    exit when current_count>=v_target;

    -- Preserve sorted candidate priority, but don't evaluate eligibility for
    -- hundreds of unused academies just to pick the next few AI entrants.
    -- Sorting keys are unchanged. The same three-rider test happens here.
    if (
      select count(*)
      from (
        select 1
        from public.youth_riders yr
        where yr.academy_id=x.academy_id
          and yr.status='academy'
          and private.youth_rider_available_for_race_v1(yr.id,r.id)
        limit 3
      ) first_three_available
    )<3 then
      continue;
    end if;

    insert into public.youth_race_invitations(
      race_id,academy_id,invitation_type,status,invited_on,response_deadline,
      priority_score,metadata
    )
    values(
      r.id,x.academy_id,'wildcard','pending',
      p_game_date,r.race_date-7,500,
      jsonb_build_object(
        'source','ai_variable_field_filler_v10',
        'target_teams',v_target
      )
    )
    on conflict(race_id,academy_id) do update
    set
      status=case
        when public.youth_race_invitations.status='accepted'
          then 'accepted'
        else 'pending'
      end,
      response_deadline=excluded.response_deadline,
      metadata=coalesce(public.youth_race_invitations.metadata,'{}'::jsonb)
        ||excluded.metadata,
      updated_at=now();

    perform private.ensure_youth_monthly_race_plan_v1(
      x.academy_id,r.season_number,extract(month from r.race_date)::integer
    );

    update public.youth_monthly_race_plans p
    set
      world_race_limit=6,
      continental_race_limit=10,
      regional_race_limit=6,
      max_monthly_cost=greatest(p.max_monthly_cost,250000),
      approved=true,
      approved_at=coalesce(p.approved_at,now())
    where p.academy_id=x.academy_id
      and p.season_number=r.season_number
      and p.month_number=extract(month from r.race_date)::integer;

    update public.youth_academy_season_budgets b
    set season_budget=greatest(b.season_budget,2000000),updated_at=now()
    where b.academy_id=x.academy_id
      and b.season_number=r.season_number;

    begin
      e_id:=private.enter_youth_race_v1(
        x.academy_id,r.id,'ai_head_coach',requested_strategy
      );
      if e_id is not null then
        current_count:=current_count+1;
      end if;
    exception when others then
      update public.youth_race_invitations
      set
        metadata=coalesce(metadata,'{}'::jsonb)||
          jsonb_build_object('fill_error',sqlerrm),
        updated_at=now()
      where race_id=r.id and academy_id=x.academy_id;
    end;
  end loop;

  return jsonb_build_object(
    'race_id',r.id,
    'teams',current_count,
    'target_teams',v_target,
    'team_limit',coalesce(r.team_limit,20),
    'target_met',current_count>=v_target
  );
end;
$function$
;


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
$function$
;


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
$function$
;


CREATE OR REPLACE FUNCTION public.sync_youth_scheduled_race_invitations_v2(p_season integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  s integer:=coalesce(p_season,public.get_current_season_number(),1);
  gd date:=public.get_current_game_date_date();
  ins_count integer:=0;
begin
  perform public.ensure_youth_competition_memberships_v1(s);

  update public.youth_races r
  set
    division_code=case
      when r.competition_class='world' then 'WORLD'
      when r.competition_class='continental'
        then private.youth_continental_division_for_country_v1(r.host_country_code)
      else private.youth_regional_division_for_country_v1(r.host_country_code)
    end,
    team_limit=20,
    min_teams=6,
    target_teams=private.youth_race_target_teams_v10(r.id,r.competition_class),
    entry_cost=500,
    invitation_response_deadline=r.race_date-7,
    updated_at=now()
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd
    and (r.division_code,r.team_limit,r.min_teams,r.target_teams,r.entry_cost,r.invitation_response_deadline) is distinct from (
      case when r.competition_class='world' then 'WORLD' when r.competition_class='continental' then private.youth_continental_division_for_country_v1(r.host_country_code) else private.youth_regional_division_for_country_v1(r.host_country_code) end,
      20,6,private.youth_race_target_teams_v10(r.id,r.competition_class),500,r.race_date-7);

  insert into public.youth_race_invitations(
    race_id,academy_id,invitation_type,status,invited_on,response_deadline,
    priority_score,metadata
  )
  select
    r.id,a.id,
    case
      when r.competition_class='regional' then 'regional_local'
      else 'wildcard'
    end,
    'pending',
    gd,
    r.race_date-7,
    1000,
    jsonb_build_object(
      'source','human_open_application_window_v8',
      'application_opens_on',r.race_date-150,
      'application_decision_on',r.race_date-7
    )
  from public.youth_races r
  join public.youth_academies a
    on a.is_active and not a.is_ai
  join public.clubs c
    on c.id=a.club_id and c.deleted_at is null
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd+7
    and r.race_date<=gd+150
    and (
      r.competition_class in ('world','continental')
      or private.youth_regional_division_for_country_v1(c.country_code)=r.division_code
    )
  on conflict(race_id,academy_id) do nothing;
  get diagnostics ins_count=row_count;

  return jsonb_build_object(
    'season_number',s,
    'invitations_added',ins_count,
    'application_window_days',150,
    'decision_days_before_race',7
  );
end;
$function$
;

-- Review candidate only. Fail closed on missing or unexpected scheduler configuration.
DO $migration$
DECLARE j record; p record;
BEGIN
  IF (SELECT count(*) FROM cron.job WHERE jobname IN ('universal-race-stage-runner-supabase-v1','race-engine-due-stage-watchdog-v1','universal-race-calculation-survival-v1','universal-race-publication-retry-v1','universal-race-calculation-guard-v1') AND active) <> 5 THEN
    RAISE EXCEPTION 'Independent production recovery controllers not verified';
  END IF;
  FOR p IN SELECT * FROM (VALUES
    ('market-ai-hourly-by-game-clock','*/15 * * * *','8-59/15 * * * *'),
    ('transfer-refresh-market-alerts-v1','15 * * * *','19 * * * *'),
    ('race-results-summary-notifications-v2','*/5 * * * *','1-59/5 * * * *'),
    ('refresh-market-values-if-new-game-month','*/5 * * * *','2-59/5 * * * *'),
    ('game-control-center-incident-telemetry-5m','*/5 * * * *','3-59/5 * * * *'),
    ('propeloton_checkpoint_transfer_cleanup_15m','*/15 * * * *','11-59/15 * * * *'),
    ('community-vote-maintenance-v1','*/15 * * * *','4-59/15 * * * *'),
    ('ppm-automatic-resource-maintenance-hourly','45 * * * *','49 * * * *')
  ) AS schedules(name,old_schedule,new_schedule) LOOP
    SELECT jobid,schedule,active INTO STRICT j FROM cron.job WHERE jobname=p.name;
    IF NOT j.active OR j.schedule NOT IN (p.old_schedule,p.new_schedule) THEN RAISE EXCEPTION 'Unexpected cron configuration: %',p.name; END IF;
    IF j.schedule<>p.new_schedule THEN PERFORM cron.alter_job(j.jobid,schedule:=p.new_schedule); END IF;
  END LOOP;
  SELECT jobid,active INTO STRICT j FROM cron.job WHERE jobname='universal-race-release-supervisor-v1';
  IF j.active THEN PERFORM cron.alter_job(j.jobid,active:=false); END IF;
  UPDATE public.system_monitor_processes SET is_enabled=false, description='Intentionally disabled redundant supervisor; independent recovery and publication jobs remain monitored.', updated_at=now() WHERE process_key='cron:universal-race-release-supervisor-v1' AND is_enabled;
  IF NOT EXISTS (SELECT 1 FROM public.system_monitor_processes WHERE process_key='cron:universal-race-release-supervisor-v1' AND NOT is_enabled) THEN RAISE EXCEPTION 'Supervisor monitor not verified'; END IF;
END $migration$;
