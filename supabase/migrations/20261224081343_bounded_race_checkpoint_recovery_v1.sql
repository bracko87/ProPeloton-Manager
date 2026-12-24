do $guard$
begin
 if md5(pg_get_functiondef('public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure)) is distinct from 'cb8c0bed9762a488e0c04b428bf39317' then
   raise exception 'Production claim changed. Review before installing recovery';
 end if;
end $guard$;
-- Recovery worker RPC. The original checkpoint stays immutable until the whole pass is ready.
create or replace function public.race_recovery_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_action text,p_data jsonb
) returns jsonb language plpgsql security invoker set search_path=pg_catalog,pg_temp as $recover$
declare
 x public.race_stage_safe_calculation_v1%rowtype;
 sh public.race_safe_checkpoint_shards_v1%rowtype;
 cp jsonb; result jsonb; original_frames jsonb; changes jsonb;
 candidate text; marker text; previous_second int; next_second int; n int;
begin
 select * into x from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
   and status='running' and step in (8,9) and lease_token=p_lease_token
   and lease_expires_at>clock_timestamp() and checkpoint_json->>'recoveryLease'=p_lease_token::text
 for update;
 if not found or exists(select from public.race_stage_authoritative_runs where stage_id=p_stage_id)
 or exists(select from public.race_stage_results where stage_id=p_stage_id)
 or exists(select from public.race_stage_calculation_quarantine_v1 where stage_id=p_stage_id)
 or not exists(select from public.race_stage_simulation_runs r
   join public.race_stage_automation_state a on a.stage_id=r.stage_id and a.simulation_run_id=r.id
   where r.id=p_simulation_run_id and r.stage_id=p_stage_id and r.status='running'
   and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
   and a.last_status not in ('published','replay_live','calculated_hidden') for update of r,a)
 then return jsonb_build_object('status','stale'); end if;
 if p_action='read' then
   return jsonb_build_object('status','ready','step',x.step,'race',x.race_id,
      'source',case when x.step=8 then x.checkpoint_text end,
      'cursor',x.checkpoint_json->>'incidentCursor','attempt',x.step_attempt_count);
 end if;
 if p_action='progress' and x.step=8 then
   marker:=p_data->>'cursor';
   previous_second:=coalesce(((x.checkpoint_json->>'incidentCursor')::jsonb->>'second')::int,30);
   next_second:=(marker::jsonb->>'second')::int;
   if next_second is null or next_second<=previous_second or next_second>previous_second+2160
      or next_second%30<>0 or octet_length(marker)>2000000 then raise exception 'Invalid incident progress'; end if;
   update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
     checkpoint_json=jsonb_build_object('incidentCursor',marker),step_attempt_count=0,
     updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
   update public.race_stage_simulation_runs set result_summary_json=result_summary_json||
     jsonb_build_object('safe_checkpoint_progress_at',clock_timestamp()) where id=p_simulation_run_id;
   perform public.universal_race_stage_survival_heartbeat_v1(p_stage_id,p_simulation_run_id,
     'safe_mode_step_8_incident_progress',jsonb_build_object('second',next_second));
   result:=jsonb_build_object('status','saved','second',next_second);
 elsif p_action='incidents' and x.step=8 then
   select string_agg(chunk_text,'' order by chunk_index),count(*) into candidate,n
    from public.race_safe_checkpoint_transfer_chunks_v1 where stage_id=p_stage_id
    and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
   if n<1 or n is distinct from (p_data->>'count')::int then raise exception 'Incomplete transfer'; end if;
   cp:=candidate::jsonb;
   if cp->>'step8Substage' is distinct from 'riders'
     or (cp-array['step8Substage','phase10Incidents','finishResolution','replayTimeline']) is distinct from
        (x.checkpoint_text::jsonb-array['baseReplayTimeline','baseFinishResolution'])
     or jsonb_typeof(cp->'phase10Incidents') is distinct from 'object'
     or jsonb_array_length(cp#>'{finishResolution,classification}') is distinct from jsonb_array_length(cp#>'{sourceInput,riders}')
     or coalesce(jsonb_array_length(cp#>'{replayTimeline,checkpoints}'),0)<1
   then raise exception 'Incident checkpoint mismatch';end if;
   result:=public.universal_race_stage_finalize_checkpoint_chunks_v1(p_stage_id,p_simulation_run_id,p_lease_token,n,8,'safe_mode_step_8_incidents_complete');
 elsif p_action='normalized' and x.step=9 then
   select * into strict sh from public.race_safe_checkpoint_shards_v1 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id for update;
   changes:=p_data->'changes';
   if jsonb_typeof(changes) is distinct from 'object' or sh.frame_count is distinct from (p_data->>'frames')::int or sh.frame_count<1
      then raise exception 'Replay count mismatch';end if;
   select jsonb_agg(frame_json order by frame_index),count(*) into original_frames,n from public.race_safe_checkpoint_frames_v1
     where stage_id=p_stage_id and frame_index>=0 and frame_index<sh.frame_count;
   if n<>sh.frame_count or jsonb_set(sh.checkpoint_meta,'{replayTimeline,checkpoints}',original_frames)
       is distinct from x.checkpoint_text::jsonb then raise exception 'Replay source mismatch';end if;
   candidate:=x.checkpoint_text;
   if changes<>'{}'::jsonb then
     if exists(select from jsonb_each(changes) c where c.key::int not between 0 and n-1 or
       (c.value->>'checkpointId') is distinct from (original_frames->(c.key::int)->>'checkpointId')
       or (c.value-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']) is distinct from
       ((original_frames->(c.key::int))-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']))
       then raise exception 'Unexpected replay changes'; end if;
     update public.race_safe_checkpoint_frames_v1 f set frame_json=c.value from jsonb_each(changes)c
       where f.stage_id=p_stage_id and f.frame_index=c.key::int;
     select jsonb_set(sh.checkpoint_meta,'{replayTimeline,checkpoints}',jsonb_agg(frame_json order by frame_index))::text
       into candidate from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id;
     update public.race_safe_checkpoint_shards_v1 set checkpoint_bytes=octet_length(candidate) where stage_id=p_stage_id;
   end if;
   result:=public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,10,candidate,'safe_mode_step_9_complete');
 else raise exception 'Invalid recovery action';end if;
 if result->>'status' is distinct from 'saved' then raise exception 'Recovery save rejected';end if;
 insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
 values(p_stage_id,x.race_id,p_simulation_run_id,'auto_checkpoint_recovery',p_action,result);
 if p_action<>'incidents' then perform public.universal_race_stage_kick_safe_worker_v1();end if;
 return result;
end $recover$;
revoke all on function public.race_recovery_v1(uuid,uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.race_recovery_v1(uuid,uuid,uuid,text,jsonb) to service_role;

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
  -- A failed shard preparation used to leave large checkpoints unclaimable.
  select s.* into v_row from public.race_stage_safe_calculation_v1 s
   where s.step in (9,10) and s.status='pending' and s.lease_token is null
     and s.updated_at<clock_timestamp()-interval '25 seconds'
     and octet_length(s.checkpoint_text)>=12000000
     and coalesce((s.checkpoint_json->>'shardAttempts')::int,0)<3
     and not exists(select from public.race_safe_checkpoint_shards_v1 h where h.stage_id=s.stage_id and h.simulation_run_id=s.simulation_run_id)
     and not exists(select from public.race_stage_authoritative_runs a where a.stage_id=s.stage_id)
     and not exists(select from public.race_stage_calculation_quarantine_v1 q where q.stage_id=s.stage_id)
     and exists(select from public.race_stage_simulation_runs r where r.id=s.simulation_run_id and r.stage_id=s.stage_id
       and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1')
   order by s.updated_at limit 1 for update of s skip locked;
  if found then
    begin
      if public.universal_race_stage_prepare_checkpoint_shards_v1(v_row.stage_id)->>'status' is distinct from 'prepared'
         then raise exception 'Incomplete shard repair'; end if;
      insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
        values(v_row.stage_id,v_row.race_id,v_row.simulation_run_id,'auto_checkpoint_recovery','missing_shards',jsonb_build_object('step',v_row.step));
    exception when others then
      update public.race_stage_safe_calculation_v1 set updated_at=clock_timestamp(),
        last_error='Shard repair failed: '||sqlstate,
        checkpoint_json=coalesce(checkpoint_json,'{}'::jsonb)||jsonb_build_object('shardAttempts',coalesce((checkpoint_json->>'shardAttempts')::int,0)+1)
        where stage_id=v_row.stage_id;
    end;
  end if;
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

  -- Resume only a pinned, supported calculation. Keep primary processing and retry ceilings.
  if ((v_row.step=8 and (v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor')
       and coalesce(v_row.checkpoint_text::jsonb->>'step8Substage','incidents')='incidents')
      or (v_row.step=9 and v_row.step_attempt_count>=1 and exists(
         select from public.race_safe_checkpoint_shards_v1 sh where sh.stage_id=v_row.stage_id and sh.simulation_run_id=v_row.simulation_run_id)))
     and exists(select from public.race_stage_simulation_runs r where r.id=v_row.simulation_run_id and r.status='running'
       and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1')
     and not exists(select from public.race_stage_calculation_quarantine_v1 where stage_id=v_row.stage_id)
  then
    declare
      source jsonb:=v_row.checkpoint_text::jsonb;
      request_id bigint;
    begin
      if (source->>'selectedEngineLaneV1'='baseline_universal' and source->>'selectedEngineSourceCommit'='10aa4634882d0c8619a65c03595b960bde1c3996')
        or (source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit'='3668d217266411773650bb36b0411d6e082e0520')
      then
        select net.http_post(
    url := 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/universal-race-checkpoint-recovery',
    headers := jsonb_build_object(
      'Content-Type','application/json',
      'x-universal-race-worker-secret',(
        select decrypted_secret
        from vault.decrypted_secrets
        where name='universal_race_worker_secret_v1'
        limit 1
      )
    ),
    body := jsonb_build_object('stage',v_row.stage_id,'run',v_row.simulation_run_id,'token',v_token),
    timeout_milliseconds := 60000
  ) into request_id;
        update public.race_stage_safe_calculation_v1
          set checkpoint_json=coalesce(checkpoint_json,'{}'::jsonb)||jsonb_build_object('recoveryLease',v_token)
          where stage_id=v_row.stage_id and lease_token=v_token;
        insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
        values(v_row.stage_id,v_row.race_id,v_row.simulation_run_id,'dispatch_checkpoint_recovery',
          'bounded_retry',jsonb_build_object('request',request_id,'step',v_row.step,'attempt',v_row.step_attempt_count+1));
        return jsonb_build_object('status','recovery_dispatched','step',v_row.step);
      end if;
    exception when others then
      raise warning 'Recovery dispatch failed for stage %, SQLSTATE %',v_row.stage_id,sqlstate;
    end;
  end if;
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
