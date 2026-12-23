\set ON_ERROR_STOP on
begin;
do $test$
declare s uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); v jsonb;
begin
 if current_database()<>'ppm_race_recovery_test' then raise exception 'Wrong database'; end if;
 insert into public.race_stage_simulation_runs(id,stage_id,status,engine_version,simulation_mode,error_message,result_summary_json,failed_at,updated_at)
 values(r,s,'failed','race_engine_ts_v1','deterministic_road_race_v1','CPU time exceeded','{"calculation_contract":"phase11b_claim_pending_v1"}',now(),now());
 insert into public.race_stage_automation_state values(s,r);
 v:=public.universal_race_stage_claim_next_due_v2('test');
 if v->>'reason' is distinct from 'automatic_resource_fallback' then raise exception 'CPU fallback failed: %',v; end if;
 if not exists(select 1 from public.race_stage_safe_calculation_v1 where stage_id=s and simulation_run_id=r) then raise exception 'Original run not preserved'; end if;
 v:=public.universal_race_stage_claim_next_due_v2('test');
 if v->>'reason' is distinct from 'single_active_calculation_guard' then raise exception 'Competing claim not blocked: %',v; end if;
 raise notice 'PASS CPU fallback and competing claim';
 update public.race_stage_simulation_runs set status='failed' where id=r;
 v:=public.universal_race_stage_resource_fallback_v1(s,r);
 if v->>'status' is distinct from 'not_eligible' then raise exception 'Checkpoint protection failed'; end if;
 delete from public.race_stage_safe_calculation_v1 where stage_id=s;
 insert into public.race_stage_authoritative_runs values(s);
 v:=public.universal_race_stage_resource_fallback_v1(s,r);
 if v->>'status' is distinct from 'not_eligible' then raise exception 'Completed protection failed'; end if;
 delete from public.race_stage_authoritative_runs where stage_id=s;
 update public.race_stage_simulation_runs set error_message='invalid input' where id=r;
 v:=public.universal_race_stage_resource_fallback_v1(s,r);
 if v->>'status' is distinct from 'not_resource_failure' then raise exception 'Nonresource error misclassified'; end if;
 v:=public.universal_race_stage_claim_next_due_v2('test');
 if v->>'status' is distinct from 'normal_claim' then raise exception 'Normal claim blocked: %',v; end if;
 raise notice 'PASS checkpoint protection, completed protection, nonresource error, normal claim';
 update public.race_stage_simulation_runs set error_message='Race calculation survival watchdog recovered an expired calculation lease.' where id=r;
 v:=public.universal_race_stage_claim_next_due_v2('test');
 if v->>'reason' is distinct from 'automatic_resource_fallback' then raise exception 'Lease fallback failed: %',v; end if;
 raise notice 'PASS expired lease fallback';
end;
$test$;
rollback;
