-- Run after candidate migrations in an isolated database or rollback transaction.
do $test$
declare v_source text; v_result jsonb;
begin
  select pg_get_functiondef('public.universal_race_stage_claim_next_due_v2(text)'::regprocedure) into v_source;
  if position('universal_race_stage_resource_fallback_v1' in v_source)=0 then raise exception 'Fallback not wired'; end if;
  if position('single_active_calculation_guard' in v_source)>position('universal_race_stage_resource_fallback_v1' in v_source) then raise exception 'Fallback precedes active worker guard'; end if;
  if position('universal_race_stage_resource_fallback_v1' in v_source)>position('universal_race_stage_claim_next_due_v2_impl(p_worker_id)' in v_source) then raise exception 'Fallback occurs after reclaim'; end if;
  v_result:=public.universal_race_stage_resource_fallback_v1(gen_random_uuid(),gen_random_uuid());
  if v_result->>'status' is distinct from 'missing_run' then raise exception 'Unknown run not rejected: %',v_result; end if;
  if has_function_privilege('anon','public.universal_race_stage_resource_fallback_v1(uuid,uuid)','EXECUTE') or has_function_privilege('authenticated','public.universal_race_stage_resource_fallback_v1(uuid,uuid)','EXECUTE') then raise exception 'Fallback exposed to client roles'; end if;
  raise notice 'Recovery database contract passed';
end;
$test$;
