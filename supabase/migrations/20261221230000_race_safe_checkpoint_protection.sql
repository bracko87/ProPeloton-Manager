-- Production definitions captured 2026-12-21. Review and test before merging.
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
$function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_enable_safe_mode_v1(p_stage_id uuid, p_simulation_run_id uuid, p_reason text, p_workload_score numeric DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_race_id uuid;
begin

  -- Preserve ownership of a checkpoint and never interrupt an active lease.
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||p_stage_id::text,0));
  if exists (
    select 1 from public.race_stage_safe_calculation_v1 sf
    where sf.stage_id=p_stage_id
      and ((sf.simulation_run_id is distinct from p_simulation_run_id
            and (sf.step>0 or sf.status in ('pending','running','completed')))
        or (sf.status='running' and sf.lease_expires_at>clock_timestamp())
        or sf.status='failed')
  ) then
    return jsonb_build_object('status','checkpoint_protected','stage_id',p_stage_id,
      'simulation_run_id',p_simulation_run_id);
  end if;

  -- Serialize recovery with new claims for this stage.
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||p_stage_id::text,0));

  if exists (
    select 1 from public.race_stage_automation_state a
    where a.stage_id=p_stage_id
      and a.simulation_run_id is distinct from p_simulation_run_id
  ) then
    return jsonb_build_object('status','stale_run','stage_id',p_stage_id,
      'simulation_run_id',p_simulation_run_id);
  end if;

  if exists (
    select 1 from public.race_stage_simulation_runs r
    where r.stage_id=p_stage_id and r.id<>p_simulation_run_id
      and r.status='running'
      and r.result_summary_json->>'calculation_contract'='universal_phase11b_calculated_hidden_v1'
  ) then
    return jsonb_build_object('status','other_run_already_calculated','stage_id',p_stage_id,
      'simulation_run_id',p_simulation_run_id);
  end if;

  select r.race_id into v_race_id
  from public.race_stage_simulation_runs r
  where r.id=p_simulation_run_id
    and r.stage_id=p_stage_id
    and r.engine_version='race_engine_ts_v1'
    and r.simulation_mode='deterministic_road_race_v1'
  for update;

  if v_race_id is null then
    return jsonb_build_object('status','missing_run','stage_id',p_stage_id,'simulation_run_id',p_simulation_run_id);
  end if;

  if exists (select 1 from public.race_stage_authoritative_runs a where a.stage_id=p_stage_id) then
    return jsonb_build_object('status','already_authoritative','stage_id',p_stage_id,'simulation_run_id',p_simulation_run_id);
  end if;

  insert into public.race_stage_safe_calculation_v1(
    stage_id,race_id,simulation_run_id,status,step,workload_score,trigger_reason,
    checkpoint_json,lease_token,lease_expires_at,step_attempt_count,total_attempt_count,last_error,
    created_at,updated_at,completed_at
  )
  values(
    p_stage_id,v_race_id,p_simulation_run_id,'pending',0,coalesce(p_workload_score,0),
    coalesce(nullif(p_reason,''),'safe_mode_requested'),
    '{}'::jsonb,null,null,0,0,null,clock_timestamp(),clock_timestamp(),null
  )
  on conflict(stage_id) do update
    set race_id=excluded.race_id,
        simulation_run_id=excluded.simulation_run_id,
        status=case
          when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
            and public.race_stage_safe_calculation_v1.status='completed' then 'completed'
          else 'pending' end,
        step=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
          then public.race_stage_safe_calculation_v1.step else 0 end,
        checkpoint_json=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
          then public.race_stage_safe_calculation_v1.checkpoint_json else '{}'::jsonb end,
        checkpoint_text=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
          then public.race_stage_safe_calculation_v1.checkpoint_text else '{}' end,
        step_attempt_count=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
          then public.race_stage_safe_calculation_v1.step_attempt_count else 0 end,
        total_attempt_count=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
          then public.race_stage_safe_calculation_v1.total_attempt_count else 0 end,
        workload_score=greatest(public.race_stage_safe_calculation_v1.workload_score,excluded.workload_score),
        trigger_reason=excluded.trigger_reason,
        lease_token=null,
        lease_expires_at=null,
        last_error=null,
        updated_at=clock_timestamp(),
        completed_at=case when public.race_stage_safe_calculation_v1.simulation_run_id=excluded.simulation_run_id
                            and public.race_stage_safe_calculation_v1.status='completed'
                          then public.race_stage_safe_calculation_v1.completed_at else null end;

  update public.race_stage_simulation_runs
     set status='running',
         started_at=case
           when coalesce((
             select sf.total_attempt_count
             from public.race_stage_safe_calculation_v1 sf
             where sf.stage_id=p_stage_id
               and sf.simulation_run_id=p_simulation_run_id
             limit 1
           ),0)=0 then clock_timestamp()
           else started_at
         end,
         failed_at=null,
         error_message=null,
         result_summary_json=coalesce(result_summary_json,'{}'::jsonb)
           || jsonb_build_object(
                'survival_phase','safe_mode_pending',
                'safe_mode_enabled',true,
                'safe_mode_reason',coalesce(nullif(p_reason,''),'safe_mode_requested'),
                'safe_mode_workload_score',coalesce(p_workload_score,0),
                'safe_mode_enabled_at_real',clock_timestamp(),
                'recovery_policy','checkpointed_safe_mode_v1'
              ),
         updated_at=clock_timestamp()
   where id=p_simulation_run_id and stage_id=p_stage_id;

  update public.race_stage_automation_state
     set last_status='running',
         last_error=null,
         last_checked_at=clock_timestamp(),
         details=coalesce(details,'{}'::jsonb)
           || jsonb_build_object(
                'survival_phase','safe_mode_pending',
                'safe_mode_enabled',true,
                'safe_mode_reason',coalesce(nullif(p_reason,''),'safe_mode_requested'),
                'safe_mode_workload_score',coalesce(p_workload_score,0),
                'recovery_policy','checkpointed_safe_mode_v1'
              ),
         updated_at=clock_timestamp()
   where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;

  delete from public.race_stage_calculation_quarantine_v1 where stage_id=p_stage_id;

  insert into public.race_engine_calculation_survival_audit_v1(
    stage_id,race_id,simulation_run_id,action,reason,details
  )
  values(
    p_stage_id,v_race_id,p_simulation_run_id,'enable_checkpointed_safe_mode',
    coalesce(nullif(p_reason,''),'safe_mode_requested'),
    jsonb_build_object(
      'workload_score',coalesce(p_workload_score,0),
      'model_version','checkpointed_safe_mode_v1'
    )
  );

  return jsonb_build_object(
    'status','safe_mode_enabled',
    'stage_id',p_stage_id,
    'simulation_run_id',p_simulation_run_id,
    'workload_score',coalesce(p_workload_score,0),
    'reason',coalesce(nullif(p_reason,''),'safe_mode_requested')
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_save_safe_step_v2(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_next_step integer, p_checkpoint_text text, p_phase text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '60s'
AS $function$
declare
  v_updated integer := 0;
begin
  if p_checkpoint_text is null or length(p_checkpoint_text)=0 then
    raise exception 'Safe checkpoint text cannot be empty';
  end if;

  update public.race_stage_safe_calculation_v1
     set step=greatest(0,p_next_step),
         checkpoint_text=p_checkpoint_text,
         checkpoint_json='{}'::jsonb,
         status='pending',
         lease_token=null,
         lease_expires_at=null,
         step_attempt_count=0,
         last_error=null,
         updated_at=clock_timestamp()
   where stage_id=p_stage_id
     and simulation_run_id=p_simulation_run_id
     and lease_token=p_lease_token
     and status='running';
  get diagnostics v_updated=row_count;

  if v_updated=0 then
    return jsonb_build_object('status','stale_lease');
  end if;

  update public.race_stage_simulation_runs
    set result_summary_json=coalesce(result_summary_json,'{}'::jsonb)||jsonb_build_object('safe_checkpoint_progress_at',clock_timestamp())
    where id=p_simulation_run_id and stage_id=p_stage_id and status='running';
  perform public.universal_race_stage_survival_heartbeat_v1(
    p_stage_id,p_simulation_run_id,
    coalesce(nullif(p_phase,''),'safe_mode_step_saved_'||p_next_step::text),
    jsonb_build_object(
      'next_step',p_next_step,
      'checkpoint_storage','ordered_json_text_v2',
      'checkpoint_bytes',octet_length(p_checkpoint_text),
      'model_version','checkpointed_safe_mode_v2'
    )
  );

  -- Large replay shard preparation runs in a separate transaction, because
  -- combining a 40MB checkpoint write and 250 frame inserts exceeded 60s.
  -- The Edge worker prepares shards before chaining the next step.
  if p_next_step < 9 then
    perform public.universal_race_stage_kick_safe_worker_v1();
  end if;

  return jsonb_build_object(
    'status','saved',
    'next_step',p_next_step,
    'checkpoint_bytes',octet_length(p_checkpoint_text)
  );
end;
$function$;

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
    v_absolute_age := clock_timestamp() - coalesce(v_run.started_at,v_run.created_at);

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
$function$;
