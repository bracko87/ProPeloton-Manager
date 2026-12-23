\set ON_ERROR_STOP on
do $$ begin if current_database() <> 'ppm_race_recovery_test' then raise exception 'Wrong database'; end if; end $$;
create table public.race_stage_simulation_runs(id uuid primary key,stage_id uuid,race_id uuid,status text,engine_version text,simulation_mode text,error_message text,result_summary_json jsonb,failed_at timestamptz,updated_at timestamptz,started_at timestamptz,created_at timestamptz);
create table public.race_stage_automation_state(stage_id uuid,simulation_run_id uuid);
create table public.race_stage_authoritative_runs(stage_id uuid);
create table public.race_stage_safe_calculation_v1(stage_id uuid,simulation_run_id uuid);
create function public.universal_race_stage_survival_recover_v1() returns jsonb language sql as $$select '{}'::jsonb$$;
create function public.universal_race_stage_claim_next_due_v2_impl(text) returns jsonb language sql as $$select '{"status":"normal_claim"}'::jsonb$$;
create function public.universal_race_stage_kick_safe_worker_v1() returns jsonb language sql as $$select '{"status":"queued"}'::jsonb$$;
create function public.universal_race_stage_enable_safe_mode_v1(uuid,uuid,text,numeric) returns jsonb language plpgsql as $$begin insert into public.race_stage_safe_calculation_v1 values($1,$2); update public.race_stage_simulation_runs set status='running' where id=$2; return '{"status":"safe_mode_enabled"}'::jsonb; end;$$;
CREATE OR REPLACE FUNCTION public.universal_race_stage_claim_next_due_v2(p_worker_id text DEFAULT 'supabase_edge_phase11b_split_payload_v2'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '25s'
AS $function$
declare
  v_survival jsonb;
  v_result jsonb;
  v_active record;
  v_recovery_pending record;
begin
  perform pg_advisory_xact_lock(
    hashtextextended('universal_race_single_active_calculation_v2', 0)
  );

  -- Run survival recovery once here. The implementation no longer repeats it.
  v_survival := public.universal_race_stage_survival_recover_v1();

  select sr.stage_id,
         sr.id as simulation_run_id,
         coalesce(nullif(sr.result_summary_json->>'survival_phase',''),'claimed') as survival_phase,
         coalesce(
           (sr.result_summary_json->>'survival_heartbeat_at_real')::timestamptz,
           sr.updated_at, sr.started_at, sr.created_at
         ) as heartbeat_at
    into v_active
  from public.race_stage_simulation_runs sr
  where sr.engine_version='race_engine_ts_v1'
    and sr.simulation_mode='deterministic_road_race_v1'
    and sr.status='running'
    and coalesce(sr.result_summary_json->>'calculation_contract','')='phase11b_claim_pending_v1'
    and not exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=sr.stage_id
    )
  order by coalesce(
    (sr.result_summary_json->>'survival_heartbeat_at_real')::timestamptz,
    sr.updated_at, sr.started_at, sr.created_at
  ) desc
  limit 1;

  if found then
    return jsonb_build_object(
      'status','worker_busy',
      'reason','single_active_calculation_guard',
      'active_stage_id',v_active.stage_id,
      'active_simulation_run_id',v_active.simulation_run_id,
      'active_phase',v_active.survival_phase,
      'active_heartbeat_at_real',v_active.heartbeat_at,
      'worker_id',coalesce(nullif(p_worker_id,''),'supabase_edge_phase11b_split_payload_v2'),
      'worker_model','single_active_calculation_v2',
      'global_worker_lock',true,
      'survival',v_survival
    );
  end if;

  select sr.stage_id,
         sr.id as simulation_run_id,
         coalesce(sr.result_summary_json->>'survival_phase','') as survival_phase,
         sr.failed_at
    into v_recovery_pending
  from public.race_stage_simulation_runs sr
  where sr.engine_version='race_engine_ts_v1'
    and sr.simulation_mode='deterministic_road_race_v1'
    and sr.status='failed'
    and sr.failed_at > clock_timestamp() - interval '2 hours'
    and coalesce(sr.result_summary_json->>'calculation_contract','')='phase11b_claim_pending_v1'
    and coalesce(sr.result_summary_json->>'survival_phase','')
        in ('pass1_resume_claimed','pass1_payload_loading','pass1_started')
    and sr.error_message='Race calculation survival watchdog recovered an expired calculation lease.'
    and not exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=sr.stage_id
    )
  order by sr.failed_at desc
  limit 1;

  if found then
    return jsonb_build_object(
      'status','worker_busy',
      'reason','pass1_emergency_fallback_pending',
      'active_stage_id',v_recovery_pending.stage_id,
      'active_simulation_run_id',v_recovery_pending.simulation_run_id,
      'active_phase',v_recovery_pending.survival_phase,
      'active_heartbeat_at_real',v_recovery_pending.failed_at,
      'worker_id',coalesce(nullif(p_worker_id,''),'supabase_edge_phase11b_split_payload_v2'),
      'worker_model','single_active_calculation_v2',
      'global_worker_lock',true,
      'survival',v_survival
    );
  end if;

  v_result := public.universal_race_stage_claim_next_due_v2_impl(p_worker_id);

  return coalesce(v_result, '{}'::jsonb)
    || jsonb_build_object(
      'worker_model','single_active_calculation_v2',
      'global_worker_lock',true,
      'survival',v_survival
    );
end;
$function$

