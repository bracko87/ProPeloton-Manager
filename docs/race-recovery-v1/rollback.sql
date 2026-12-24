-- Only restore the previous claim implementation when no recoveries are in flight.
do $guard$
begin
 if exists(select from public.race_stage_safe_calculation_v1 where status in ('pending','running')) or md5(pg_get_functiondef('public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure)) is distinct from '5f925c010d99b212895490c0946befc0' then raise exception 'Queue active or claim changed';end if;
end $guard$;
CREATE OR REPLACE FUNCTION public.universal_race_stage_claim_safe_step_v2(p_worker_id text DEFAULT 'safe_edge_v2'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '60s'
AS $function$
declare
  v_row public.race_stage_safe_calculation_v1%rowtype;
  v_token uuid := gen_random_uuid();
begin
  select *
    into v_row
  from public.race_stage_safe_calculation_v1 s
  where s.status in ('pending','running')
    and (s.lease_expires_at is null or s.lease_expires_at < clock_timestamp())
    and (
      s.step < 9
      or octet_length(s.checkpoint_text) < 12000000
      or exists (
        select 1 from public.race_safe_checkpoint_shards_v1 shards
        where shards.stage_id=s.stage_id
          and shards.simulation_run_id=s.simulation_run_id
      )
    )
    and not exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=s.stage_id
    )
  order by s.updated_at asc
  for update skip locked
  limit 1;

  if not found then
    return jsonb_build_object('status','idle');
  end if;
  -- Stop infinite replay-build claims (observed >150 retries at step 8).
  -- Preserve checkpoint_text and simulation identity for an explicit, audited recovery.
  -- Bound repeat submission of large checkpoint step 9 while preserving replay state.

  -- Replay construction can exhaust the Edge CPU budget without producing a
  -- SQL error. Bound this CPU retry cycle, keep the 4 MB+ preserved checkpoint
  -- for a reviewed engine upgrade, and free the worker to process other races.
  if v_row.step=7 and v_row.step_attempt_count >= 6 then
    update public.race_stage_safe_calculation_v1
    set status='failed',lease_token=null,lease_expires_at=null,
      last_error='Step 7 replay CPU budget exhausted after six attempts; intact pre-replay checkpoint quarantined for an engine upgrade.',
      completed_at=clock_timestamp(),updated_at=clock_timestamp()
    where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id
      and step=7 and status in ('running','pending');

    insert into public.race_stage_calculation_quarantine_v1(
      stage_id,reason,attempt_count,quarantined_at,details
    ) values(
      v_row.stage_id,'safe_step7_cpu_budget_exhausted',v_row.step_attempt_count,
      clock_timestamp(),jsonb_build_object(
        'simulation_run_id',v_row.simulation_run_id,
        'safe_step',7,
        'checkpoint_preserved',true,
        'retry_limit',6,
        'source_commit',coalesce(v_row.checkpoint_text::jsonb->>'selectedEngineSourceCommit','unknown'),
        'selected_engine_lane',coalesce(v_row.checkpoint_text::jsonb->>'selectedEngineLaneV1','unknown'),
        'repair_required','optimize_replay_generation_then_supervised_resume',
        'model','bounded_safe_step7_replay_cpu_guard_v1'
      )
    ) on conflict(stage_id) do update
    set reason=excluded.reason,attempt_count=excluded.attempt_count,
        quarantined_at=excluded.quarantined_at,details=excluded.details;

    update public.race_stage_simulation_runs
    set status='failed',failed_at=clock_timestamp(),
      error_message='Replay generation exhausted the Edge CPU budget at safe step 7; checkpoint safely quarantined.',
      result_summary_json=coalesce(result_summary_json,'{}'::jsonb)
        || jsonb_build_object(
             'calculation_status','failed',
             'survival_phase','safe_step7_cpu_exhausted',
             'safe_step7_attempt_count',v_row.step_attempt_count,
             'safe_checkpoint_preserved',true,
             'recovery_policy','bounded_safe_step7_replay_cpu_guard_v1'
           ),
      updated_at=clock_timestamp()
    where id=v_row.simulation_run_id and stage_id=v_row.stage_id
      and not exists(select 1 from public.race_stage_authoritative_runs a where a.stage_id=v_row.stage_id);

    update public.race_stage_automation_state
    set last_status='recovering',
        last_error='Safe-mode replay step 7 exhausted its CPU retry budget; checkpoint preserved for supervised repair.',
        last_checked_at=clock_timestamp(),
        details=coalesce(details,'{}'::jsonb)||jsonb_build_object(
          'survival_phase','safe_step7_cpu_exhausted',
          'safe_step7_attempt_count',v_row.step_attempt_count,
          'checkpoint_preserved',true,
          'retry_policy','bounded_safe_step7_replay_cpu_guard_v1'
        ),
        updated_at=clock_timestamp()
    where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;

    insert into public.race_engine_calculation_survival_audit_v1(
      stage_id,race_id,simulation_run_id,action,reason,details
    ) values(v_row.stage_id,v_row.race_id,v_row.simulation_run_id,
       'quarantine_safe_step7','cpu_retry_budget_exhausted',
       jsonb_build_object('attempts',v_row.step_attempt_count,
         'checkpoint_preserved',true,'automatic_retries_stopped',true));
    return jsonb_build_object(
      'status','retry_limit_handoff','reason','safe_step7_cpu_budget_exhausted',
      'stage_id',v_row.stage_id,'step',7,
      'attempts',v_row.step_attempt_count,
      'checkpoint_preserved',true
    );
  end if;


  -- Preserve exhausted checkpoints and prevent full calculation restart.
  if (v_row.step=8 and v_row.step_attempt_count>=5)
     or (v_row.step=9 and v_row.step_attempt_count>=6) then
    insert into public.race_stage_calculation_quarantine_v1(stage_id,reason,attempt_count,quarantined_at,details)
    values(v_row.stage_id,'safe_checkpoint_retry_exhausted',v_row.step_attempt_count,clock_timestamp(),
      jsonb_build_object('simulation_run_id',v_row.simulation_run_id,'safe_step',v_row.step,'checkpoint_preserved',true,'model','bounded_safe_checkpoint_guard_v1'))
    on conflict(stage_id) do update set reason=excluded.reason,attempt_count=excluded.attempt_count,quarantined_at=excluded.quarantined_at,details=excluded.details;
    update public.race_stage_simulation_runs set status='failed',failed_at=clock_timestamp(),
      error_message='Safe checkpoint retry budget exhausted; checkpoint preserved.',
      result_summary_json=coalesce(result_summary_json,'{}'::jsonb)||jsonb_build_object('calculation_status','failed','survival_phase','safe_checkpoint_retry_exhausted','safe_checkpoint_preserved',true),
      updated_at=clock_timestamp()
    where id=v_row.simulation_run_id and stage_id=v_row.stage_id and status='running'
      and not exists(select 1 from public.race_stage_authoritative_runs a where a.stage_id=v_row.stage_id);
    insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
    values(v_row.stage_id,v_row.race_id,v_row.simulation_run_id,'quarantine_safe_checkpoint','safe_checkpoint_retry_exhausted',jsonb_build_object('step',v_row.step,'attempts',v_row.step_attempt_count,'checkpoint_preserved',true));
  end if;

  if v_row.step=9 and v_row.step_attempt_count >= 6 then
    update public.race_stage_safe_calculation_v1
       set status='failed', lease_token=null, lease_expires_at=null,
           last_error='Step 9 retry limit reached; checkpoint preserved for supervised finalization.',
           completed_at=clock_timestamp(), updated_at=clock_timestamp()
     where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    update public.race_stage_automation_state
       set last_status='recovering',
           last_error='Step 9 retry limit reached; supervised finalization required.',
           last_checked_at=clock_timestamp(),
           details=coalesce(details,'{}'::jsonb) || jsonb_build_object('survival_phase','safe_step9_retry_exhausted','retry_count',v_row.step_attempt_count,'checkpoint_preserved',true),
           updated_at=clock_timestamp()
     where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    return jsonb_build_object('status','retry_limit_handoff','stage_id',v_row.stage_id,'step',v_row.step,'attempts',v_row.step_attempt_count);
  end if;
  if v_row.step=8 and v_row.step_attempt_count >= 5 then
    update public.race_stage_safe_calculation_v1
       set status='failed', lease_token=null, lease_expires_at=null,
           last_error='Step 8 retry limit reached; checkpoint preserved for supervised engine repair.',
           completed_at=clock_timestamp(), updated_at=clock_timestamp()
     where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    update public.race_stage_automation_state
       set last_status='recovering',
           last_error='Step 8 retry limit reached; supervised replay-engine repair required.',
           last_checked_at=clock_timestamp(),
           details=coalesce(details,'{}'::jsonb) || jsonb_build_object('survival_phase','safe_step8_retry_exhausted','retry_count',v_row.step_attempt_count,'checkpoint_preserved',true),
           updated_at=clock_timestamp()
     where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    return jsonb_build_object('status','retry_limit_handoff','stage_id',v_row.stage_id,'step',v_row.step,'attempts',v_row.step_attempt_count);
  end if;
  if v_row.step=4 and v_row.step_attempt_count >= 3 then
    update public.race_stage_safe_calculation_v1
       set status='failed',
           lease_token=null,
           lease_expires_at=null,
           last_error='Phase 4 CPU retry budget exhausted; handed to emergency fallback.',
           completed_at=clock_timestamp(),
           updated_at=clock_timestamp()
     where stage_id=v_row.stage_id
       and simulation_run_id=v_row.simulation_run_id;

    update public.race_stage_simulation_runs
       set status='failed',
           failed_at=clock_timestamp(),
           error_message='Checkpointed Phase 4 exceeded the Edge CPU retry budget; emergency fallback requested.',
           result_summary_json=coalesce(result_summary_json,'{}'::jsonb)
             || jsonb_build_object(
                  'calculation_status','failed',
                  'survival_phase','safe_step4_cpu_exhausted',
                  'safe_step4_attempt_count',v_row.step_attempt_count,
                  'safe_step4_total_attempt_count',v_row.total_attempt_count,
                  'safe_step4_handoff_at_real',clock_timestamp(),
                  'recovery_policy','bounded_phase4_then_emergency_fallback_v1'
                ),
           updated_at=clock_timestamp()
     where id=v_row.simulation_run_id;

    update public.race_stage_automation_state
       set last_status='recovering',
           last_error='Phase 4 exceeded the Edge CPU retry budget; emergency fallback queued.',
           last_checked_at=clock_timestamp(),
           details=coalesce(details,'{}'::jsonb)
             || jsonb_build_object(
                  'survival_phase','safe_step4_cpu_exhausted',
                  'safe_step4_attempt_count',v_row.step_attempt_count,
                  'recovery_policy','bounded_phase4_then_emergency_fallback_v1',
                  'fallback_queued_at_real',clock_timestamp()
                ),
           updated_at=clock_timestamp()
     where stage_id=v_row.stage_id
       and simulation_run_id=v_row.simulation_run_id;

    return jsonb_build_object(
      'status','fallback_handoff',
      'stage_id',v_row.stage_id,
      'simulation_run_id',v_row.simulation_run_id,
      'step',v_row.step,
      'step_attempt_count',v_row.step_attempt_count,
      'total_attempt_count',v_row.total_attempt_count,
      'recovery_policy','bounded_phase4_then_emergency_fallback_v1'
    );
  end if;

  update public.race_stage_safe_calculation_v1
     set status='running',
         lease_token=v_token,
         lease_expires_at=clock_timestamp()+interval '90 seconds',
         step_attempt_count=step_attempt_count+1,
         total_attempt_count=total_attempt_count+1,
         updated_at=clock_timestamp()
   where stage_id=v_row.stage_id;

  perform public.universal_race_stage_survival_heartbeat_v1(
    v_row.stage_id,
    v_row.simulation_run_id,
    'safe_mode_step_'||v_row.step::text,
    jsonb_build_object(
      'worker_id',coalesce(nullif(p_worker_id,''),'safe_edge_v2'),
      'step',v_row.step,
      'step_attempt_count',v_row.step_attempt_count+1,
      'total_attempt_count',v_row.total_attempt_count+1,
      'workload_score',v_row.workload_score,
      'checkpoint_storage','ordered_json_text_v2',
      'model_version','checkpointed_safe_mode_v2'
    )
  );

  return jsonb_build_object(
    'status','claimed',
    'stage_id',v_row.stage_id,
    'race_id',v_row.race_id,
    'simulation_run_id',v_row.simulation_run_id,
    'step',v_row.step,
    'checkpoint_text',case when v_row.step>=9 then null else v_row.checkpoint_text end,
    'checkpoint_sharded',v_row.step>=9 and exists(
      select 1 from public.race_safe_checkpoint_shards_v1 c
      where c.stage_id=v_row.stage_id and c.simulation_run_id=v_row.simulation_run_id
    ),
    'checkpoint_pgp_base64',case when v_row.step>=9 and not exists(
      select 1 from public.race_safe_checkpoint_shards_v1 c
      where c.stage_id=v_row.stage_id and c.simulation_run_id=v_row.simulation_run_id
    ) then
      encode(extensions.pgp_sym_encrypt(
        v_row.checkpoint_text,
        'safe_checkpoint:'||v_row.stage_id::text,
        'compress-algo=1'
      ),'base64')
      else null end,
    'lease_token',v_token,
    'step_attempt_count',v_row.step_attempt_count+1,
    'total_attempt_count',v_row.total_attempt_count+1,
    'workload_score',v_row.workload_score,
    'trigger_reason',v_row.trigger_reason
  );
end;
$function$
;
