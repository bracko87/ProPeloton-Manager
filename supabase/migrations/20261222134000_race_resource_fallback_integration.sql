-- Preserve the existing controller and inject recovery before its failed-run reclaim.
-- Fail closed if the deployed controller differs from the reviewed definition.
do $migration$
declare v_source text; v_anchor text := '  select sr.stage_id,'; v_insert text;
begin
  select pg_get_functiondef('public.universal_race_stage_claim_next_due_v2(text)'::regprocedure) into v_source;
  if position('universal_race_stage_resource_fallback_v1' in v_source)>0 then return; end if;
  if position('v_survival := public.universal_race_stage_survival_recover_v1();' in v_source)=0
     or position('v_result := public.universal_race_stage_claim_next_due_v2_impl(p_worker_id);' in v_source)=0
     or position('  select sr.stage_id,' in v_source)=0 then
    raise exception 'Unexpected claim controller; review required';
  end if;
  v_insert := $body$
  -- Only recover after the existing active-run guard has found no active run.
  select sr.stage_id, sr.id as simulation_run_id
    into v_recovery_pending
  from public.race_stage_simulation_runs sr
  join public.race_stage_automation_state a on a.stage_id=sr.stage_id and a.simulation_run_id=sr.id
  where sr.status='failed' and sr.engine_version='race_engine_ts_v1'
    and sr.simulation_mode='deterministic_road_race_v1'
    and sr.failed_at > clock_timestamp()-interval '2 hours'
    and sr.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
    and not exists(select 1 from public.race_stage_authoritative_runs x where x.stage_id=sr.stage_id)
    and not exists(select 1 from public.race_stage_safe_calculation_v1 x where x.stage_id=sr.stage_id)
    and (coalesce(sr.error_message,'') ~* '(WORKER_RESOURCE_LIMIT|CPU time exceeded|memory limit|expired calculation lease|hard 15-minute wall-clock)'
      or coalesce(sr.result_summary_json->'error_details'->>'reason','') in ('expired_phase_aware_calculation_lease_without_authoritative_result','hard_wall_clock_runtime_limit_exceeded'))
  order by sr.failed_at asc limit 1;
  if found then
    v_result := public.universal_race_stage_resource_fallback_v1(v_recovery_pending.stage_id,v_recovery_pending.simulation_run_id);
    if v_result->>'status'='safe_mode_enabled' then
      perform public.universal_race_stage_kick_safe_worker_v1();
      return jsonb_build_object('status','worker_busy','reason','automatic_resource_fallback','recovery',v_result,'survival',v_survival);
    end if;
  end if;

$body$;
  -- Locate the second SELECT by its stable target variable, independent of line endings.
  v_anchor := '  select sr.stage_id,';
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 2 then
    raise exception 'Expected exactly two controller queries';
  end if;
  declare v_first integer; v_second integer;
  begin
    v_first := strpos(v_source,v_anchor);
    v_second := v_first + strpos(substr(v_source,v_first+1),v_anchor);
    if strpos(substr(v_source,1,v_second-1),'single_active_calculation_guard')=0
       or strpos(substr(v_source,v_second),'into v_recovery_pending')=0 then
      raise exception 'Unexpected controller query order';
    end if;
    execute overlay(v_source placing v_insert from v_second for 0);
  end;
end;
$migration$;
