-- Exact existing retry behavior retained unless step 10 has a
-- known deterministic validation failure or reaches the transport retry cap.
create or replace function public.universal_race_stage_fail_safe_step_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_error text
) returns jsonb language plpgsql security definer set search_path=public,pg_temp set statement_timeout='60s' as $$
declare v_row public.race_stage_safe_calculation_v1%rowtype;
        v_attempt integer; v_reason text; v_contract text;
begin
 select * into v_row from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
   and lease_token=p_lease_token and status='running' for update;
 if not found then return jsonb_build_object('status','stale_lease');end if;
 if v_row.step=10 then
   select result_summary_json->>'calculation_contract' into v_contract
   from public.race_stage_simulation_runs where id=p_simulation_run_id and stage_id=p_stage_id;
   if v_contract='universal_phase11b_calculated_hidden_v1' or exists(
      select 1 from public.race_stage_authoritative_runs where stage_id=p_stage_id) then
      return jsonb_build_object('status','submission_committed_reconcile_required');
   end if;
   if p_error ~* 'Submission resource budget exceeded' then
      v_reason:='safe_step10_submission_budget_exceeded';
   elsif p_error ~ '^(Pilot replay synchronization failed:|Universal replay synchronization failed:|Phase 7 \+ 8 acceptance audit failed:|Phase 9 acceptance audit failed:)' then
      v_reason:='safe_step10_deterministic_validation';
   elsif v_row.step_attempt_count>=3 and
      p_error ~ '^universal_race_stage_submit_chunked_(calculation|with_receipt)_v1:' and
      p_error ~* '(500|502|503|504|520|522|524|failed to fetch|timeout|connection)' then
      v_reason:='safe_step10_transport_retry_exhausted';
   end if;
 end if;
 if v_reason is not null and v_contract='phase11b_claim_pending_v1' then
   insert into public.race_stage_calculation_quarantine_v1(stage_id,reason,attempt_count,quarantined_at,details)
   values(p_stage_id,v_reason,v_row.step_attempt_count,clock_timestamp(),
     jsonb_build_object('simulation_run_id',p_simulation_run_id,'safe_step',10,'checkpoint_preserved',true,'transfer_chunks_preserved',true))
   on conflict(stage_id) do update set reason=excluded.reason,attempt_count=excluded.attempt_count,
     quarantined_at=excluded.quarantined_at,details=excluded.details;
   update public.race_stage_safe_calculation_v1 set status='failed',lease_token=null,lease_expires_at=null,
      last_error=left(coalesce(p_error,'Unknown safe-step error'),10000),completed_at=clock_timestamp(),updated_at=clock_timestamp()
      where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
   perform set_config('app.race_engine_writer_family','typescript',true);
   update public.race_stage_simulation_runs set status='failed',failed_at=clock_timestamp(),
      error_message=left(p_error,10000),result_summary_json=coalesce(result_summary_json,'{}'::jsonb)||
      jsonb_build_object('calculation_status','failed','survival_phase',v_reason,'safe_checkpoint_preserved',true),
      updated_at=clock_timestamp() where id=p_simulation_run_id and stage_id=p_stage_id;
   update public.race_stage_automation_state set last_status='recovering',
      last_error=left(p_error,10000),last_checked_at=clock_timestamp(),
      details=coalesce(details,'{}'::jsonb)||jsonb_build_object('survival_phase',v_reason,'checkpoint_preserved',true),
      updated_at=clock_timestamp() where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
   insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
      values(p_stage_id,v_row.race_id,p_simulation_run_id,'quarantine_safe_step10',v_reason,
      jsonb_build_object('attempts',v_row.step_attempt_count,'checkpoint_preserved',true,'transfer_chunks_preserved',true));
   return jsonb_build_object('status','retry_limit_handoff','reason',v_reason,'checkpoint_preserved',true);
 end if;
 update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
   last_error=left(coalesce(p_error,'Unknown safe-step error'),10000),updated_at=clock_timestamp()
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token and status='running'
 returning step_attempt_count into v_attempt;
 if v_attempt is null then return jsonb_build_object('status','stale_lease');end if;
 perform public.universal_race_stage_survival_heartbeat_v1(p_stage_id,p_simulation_run_id,'safe_mode_step_failed',
   jsonb_build_object('error',left(coalesce(p_error,'Unknown safe-step error'),10000),'step_attempt_count',v_attempt,'model_version','checkpointed_safe_mode_v1'));
 return jsonb_build_object('status','retry_pending','step_attempt_count',v_attempt);
end $$;
revoke all on function public.universal_race_stage_fail_safe_step_v1(uuid,uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.universal_race_stage_fail_safe_step_v1(uuid,uuid,uuid,text) to service_role;
