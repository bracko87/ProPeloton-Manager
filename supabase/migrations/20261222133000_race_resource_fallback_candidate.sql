-- Candidate helper: call before reclaiming a failed primary run, outside submit locks.
create or replace function public.universal_race_stage_resource_fallback_v1(p_stage_id uuid,p_run_id uuid)
returns jsonb language plpgsql security definer set search_path to public,pg_temp as $$
declare v_run public.race_stage_simulation_runs%rowtype; v_result jsonb;
begin
  -- Match the failure handler's submit lock before taking the claim lock.
  perform pg_advisory_xact_lock(hashtextextended('phase11b_submit:'||p_stage_id::text,0));
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||p_stage_id::text,0));
  select * into v_run from public.race_stage_simulation_runs
    where id=p_run_id and stage_id=p_stage_id for update;
  if not found then return jsonb_build_object('status','missing_run'); end if;
  if v_run.status is distinct from 'failed' or v_run.engine_version is distinct from 'race_engine_ts_v1'
    or v_run.simulation_mode is distinct from 'deterministic_road_race_v1'
    or exists(select 1 from public.race_stage_authoritative_runs where stage_id=p_stage_id)
    or exists(select 1 from public.race_stage_safe_calculation_v1 where stage_id=p_stage_id)
    or coalesce(v_run.result_summary_json->>'calculation_contract','')='universal_phase11b_calculated_hidden_v1'
  then return jsonb_build_object('status','not_eligible'); end if;
  if not (coalesce(v_run.error_message,'') ~* '(WORKER_RESOURCE_LIMIT|CPU time exceeded|memory limit|expired calculation lease|hard 15-minute wall-clock)'
    or coalesce(v_run.result_summary_json->'error_details'->>'reason','') in ('expired_phase_aware_calculation_lease_without_authoritative_result','hard_wall_clock_runtime_limit_exceeded'))
  then return jsonb_build_object('status','not_resource_failure'); end if;
  v_result := public.universal_race_stage_enable_safe_mode_v1(p_stage_id,p_run_id,'automatic_primary_resource_failure',0);
  return v_result;
end;
$$;
revoke all on function public.universal_race_stage_resource_fallback_v1(uuid,uuid) from public,anon,authenticated;
grant execute on function public.universal_race_stage_resource_fallback_v1(uuid,uuid) to service_role;
