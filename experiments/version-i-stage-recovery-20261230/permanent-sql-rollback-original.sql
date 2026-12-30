CREATE OR REPLACE FUNCTION public.universal_race_stage_fail_safe_step_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_error text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '60s'
AS $function$
declare
  v_attempt integer;
begin
  update public.race_stage_safe_calculation_v1
     set status='pending',
         lease_token=null,
         lease_expires_at=null,
         last_error=left(coalesce(p_error,'Unknown safe-step error'),10000),
         updated_at=clock_timestamp()
   where stage_id=p_stage_id
     and simulation_run_id=p_simulation_run_id
     and lease_token=p_lease_token
     and status='running'
  returning step_attempt_count into v_attempt;

  if v_attempt is null then
    return jsonb_build_object('status','stale_lease');
  end if;

  perform public.universal_race_stage_survival_heartbeat_v1(
    p_stage_id,p_simulation_run_id,'safe_mode_step_failed',
    jsonb_build_object(
      'error',left(coalesce(p_error,'Unknown safe-step error'),10000),
      'step_attempt_count',v_attempt,
      'model_version','checkpointed_safe_mode_v1'
    )
  );

  return jsonb_build_object('status','retry_pending','step_attempt_count',v_attempt);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.universal_race_stage_submit_calculation_v1(p_stage_id uuid, p_simulation_run_id uuid, p_input_snapshot jsonb, p_universal_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '110s'
 SET lock_timeout TO '5s'
AS $function$
declare
  v_run public.race_stage_simulation_runs%rowtype;
  v_manifest jsonb;
  v_input_hash text;
  v_output_hash text;
  v_stage_start_game_at timestamp without time zone;
begin
  if p_stage_id is null or p_simulation_run_id is null or p_input_snapshot is null or p_universal_result is null then
    raise exception using errcode = '22023', message = 'stage_id, simulation_run_id, input_snapshot and universal output are required';
  end if;


  -- The 6 October Bačka pilot is a mandatory source-pinned release.
  -- Also covers Safe Resume: chunked output submits through this RPC.
  -- All other stage IDs retain their pre-existing validation contract.
  if p_stage_id in ('5523cf76-8fd4-4a12-ab28-7f285c9829ff'::uuid, '335708f7-d56a-4816-9068-38399e8f74e3'::uuid) and (
    coalesce(p_universal_result #>> '{verification,selectedEngineLaneV1}',
             p_universal_result #>> '{verification,engineLaneV1}', '') <> 'experimental_breakaway_v1'
    or coalesce(p_universal_result #>> '{verification,primarySourceCommit}', '') <> 'decf613ae309ee9f1216c2085a4f69deab255260'
    or lower(coalesce(p_universal_result #>> '{verification,fallbackUsed}', 'false')) <> 'false'
  ) then
    raise exception using errcode='23514',
      message='Mandatory Breakaway V1 provenance rejected: expected experimental_breakaway_v1 and reviewed source commit.';
  end if;


  if p_stage_id='7f69e552-b116-453c-bf55-16ef655ea021'::uuid and (
    coalesce(p_universal_result#>>'{verification,selectedEngineLaneV1}',
             p_universal_result#>>'{verification,engineLaneV1}', '')<>'experimental_breakaway_v1'
    or coalesce(p_universal_result#>>'{verification,primarySourceCommit}', '')<>'e00c4e694c0629efa5b06497dd514b505b166934'
    or lower(coalesce(p_universal_result#>>'{verification,fallbackUsed}', 'false'))<>'false'
    or lower(coalesce(p_universal_result#>>'{verification,rawReplaySynchronized}', 'true'))='false'
    or lower(coalesce(p_universal_result#>>'{verification,replayQuality}', 'ok'))='degraded'
  ) then
    raise exception using errcode='23514',message='Tacx Zeeland specialist engine lane, reviewed source or replay unacceptable';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('phase11b_submit:' || p_stage_id::text, 0));
  perform set_config('app.race_engine_writer_family', 'typescript', true);

  select * into v_run
  from public.race_stage_simulation_runs run
  where run.id = p_simulation_run_id
    and run.stage_id = p_stage_id
    and run.engine_version = 'race_engine_ts_v1'
    and run.simulation_mode = 'deterministic_road_race_v1'
  for update;

  if not found then raise exception 'Claimed Phase 11B run was not found.'; end if;

  -- Idempotent duplicate submission guard. The first identical hidden result wins.
  if coalesce(v_run.result_summary_json ->> 'calculation_contract', '') =
       'universal_phase11b_calculated_hidden_v1'
  then
    v_input_hash := md5(p_input_snapshot::text);
    v_output_hash := md5(p_universal_result::text);

    if coalesce(v_run.result_summary_json ->> 'input_hash_md5','') <> v_input_hash
       or coalesce(v_run.result_summary_json ->> 'output_hash_md5','') <> v_output_hash
    then
      raise exception 'Run % already has a different calculated hidden output.', p_simulation_run_id;
    end if;

    -- An identical late submit must not reopen an officially published stage.
    if v_run.status='completed' or exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=p_stage_id
    ) then
      if v_run.status='completed' and exists (
        select 1 from public.race_stage_authoritative_runs a
        where a.stage_id=p_stage_id and a.simulation_run_id=p_simulation_run_id
      ) then
        return jsonb_build_object(
          'status','already_published',
          'stage_id',p_stage_id,
          'race_id',v_run.race_id,
          'simulation_run_id',p_simulation_run_id,
          'input_hash_md5',v_input_hash,
          'output_hash_md5',v_output_hash,
          'phase11_manifest_ready',true,
          'idempotent_duplicate_submit',true
        );
      end if;
      raise exception 'Official authority or completed run conflicts with duplicate submission; supervised review required.';
    end if;

    update public.race_stage_simulation_runs
       set status='running', failed_at=null, error_message=null,
           result_summary_json =
             (coalesce(result_summary_json,'{}'::jsonb)-'failed_at_real'-'error_details')
             || jsonb_build_object(
                  'calculation_status','calculated_hidden',
                  'duplicate_submit_reconciled_at_real',clock_timestamp()
                ),
           updated_at=clock_timestamp()
     where id=p_simulation_run_id;

    update public.race_stage_automation_state
       set last_status='calculated_hidden', last_error=null,
           last_checked_at=clock_timestamp(),
           details=coalesce(details,'{}'::jsonb)
             || jsonb_build_object(
                  'duplicate_submit_reconciled_at_real',clock_timestamp(),
                  'manifest_ready',true
                ),
           updated_at=clock_timestamp()
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;

    return jsonb_build_object(
      'status','calculated_hidden',
      'contract','universal_phase11b_calculated_hidden_v1',
      'stage_id',p_stage_id,
      'race_id',v_run.race_id,
      'simulation_run_id',p_simulation_run_id,
      'input_hash_md5',v_input_hash,
      'output_hash_md5',v_output_hash,
      'phase11_manifest_ready',true,
      'idempotent_duplicate_submit',true
    );
  end if;

  if v_run.status <> 'running' then
    if v_run.status='failed'
       and exists (
         select 1
         from public.race_stage_safe_calculation_v1 sf
         where sf.stage_id=p_stage_id
           and sf.simulation_run_id=p_simulation_run_id
           and sf.status='running'
           and sf.step>=9
           and sf.lease_token is not null
           and sf.lease_expires_at>clock_timestamp()
       )
    then
      update public.race_stage_simulation_runs
      set status='running',
          failed_at=null,
          error_message=null,
          result_summary_json=
            (coalesce(result_summary_json,'{}'::jsonb)-'failed_at_real'-'error_details')
            || jsonb_build_object(
                 'safe_mode_recovery_revived_at_real',clock_timestamp(),
                 'safe_mode_recovery_revived_from_status','failed'
               ),
          updated_at=clock_timestamp()
      where id=p_simulation_run_id;

      select * into v_run
      from public.race_stage_simulation_runs run
      where run.id=p_simulation_run_id
      for update;
    else
      raise exception 'Run % is not running.', p_simulation_run_id;
    end if;
  end if;

  if coalesce(v_run.result_summary_json ->> 'calculation_contract', '') <> 'phase11b_claim_pending_v1' then
    raise exception 'Run % is not a Phase 11B pending claim.', p_simulation_run_id;
  end if;

  if coalesce(p_input_snapshot #>> '{engine,engineKey}', '') <> 'ppm_universal_race_v1'
     or coalesce(p_input_snapshot #>> '{engine,engineVersion}', '') <> '1'
     or coalesce(p_input_snapshot #>> '{stage,stageId}', '') <> p_stage_id::text
     or coalesce(p_input_snapshot #>> '{race,raceId}', '') <> v_run.race_id::text
  then
    raise exception 'Universal input identity does not match the claimed run.';
  end if;

  if coalesce(p_universal_result ->> 'contractVersion', '') <> 'universal_race_stage_output_v1'
     or coalesce(p_universal_result ->> 'engineKey', '') <> 'ppm_universal_race_v1'
     or coalesce(p_universal_result ->> 'engineVersion', '') <> '1'
     or coalesce(p_universal_result ->> 'stageId', '') <> p_stage_id::text
     or coalesce(p_universal_result ->> 'raceId', '') <> v_run.race_id::text
     or coalesce(p_universal_result #>> '{universalResult,validationPassed}', '') <> 'true'
  then
    raise exception 'Universal output identity/contract is invalid.';
  end if;

  v_manifest := coalesce(p_universal_result -> 'applicationManifest', '{}'::jsonb);
  if coalesce(v_manifest ->> 'contractVersion', '') <> 'universal_phase11_application_manifest_v1'
     or not coalesce((v_manifest ->> 'readyForApplication')::boolean, false)
     or coalesce((v_manifest ->> 'persistenceApplied')::boolean, true)
  then
    raise exception 'Phase 11 application manifest is missing, invalid, or already applied.';
  end if;

  if jsonb_array_length(coalesce(v_manifest -> 'riderStateRows', '[]'::jsonb)) = 0 then
    raise exception 'Phase 11 application manifest contains no rider-state rows.';
  end if;

  select stage.stage_date::timestamp
      + make_interval(hours => coalesce(stage.planned_start_hour_number, 12), mins => coalesce(stage.planned_start_minute, 0))
  into v_stage_start_game_at
  from public.race_stages stage
  where stage.id = p_stage_id;

  v_input_hash := md5(p_input_snapshot::text);
  v_output_hash := md5(p_universal_result::text);

  update public.race_stage_simulation_runs
  set input_snapshot_json = p_input_snapshot,
      result_summary_json = jsonb_build_object(
        'calculation_contract', 'universal_phase11b_calculated_hidden_v1',
        'contractVersion', p_universal_result ->> 'contractVersion',
        'engineKey', p_universal_result ->> 'engineKey',
        'engineVersion', p_universal_result ->> 'engineVersion',
        'raceId', p_universal_result ->> 'raceId',
        'stageId', p_universal_result ->> 'stageId',
        'calculation_status', 'calculated_hidden',
        'calculated_at_real', clock_timestamp(),
        'stage_start_game_at', v_stage_start_game_at,
        'input_hash_md5', v_input_hash,
        'output_hash_md5', v_output_hash,
        'output_snapshot', p_universal_result,
        
        'application_manifest', v_manifest,
        'official_outputs_persisted', false,
        'phase11_persistence_applied', false,
        'results_published', false,
        'verification_only', false
      ),
      error_message = null,
      failed_at = null,
      updated_at = clock_timestamp()
  where id = p_simulation_run_id;

  update public.race_stage_automation_state
  set last_status = 'calculated_hidden',
      last_checked_at = clock_timestamp(),
      last_error = null,
      details = coalesce(details, '{}'::jsonb) || jsonb_build_object(
        'calculated_at_real', clock_timestamp(),
        'input_hash_md5', v_input_hash,
        'output_hash_md5', v_output_hash,
        'manifest_ready', true,
        'verification_only', false
      ),
      updated_at = clock_timestamp()
  where stage_id = p_stage_id
    and simulation_run_id = p_simulation_run_id;

  return jsonb_build_object(
    'status', 'calculated_hidden',
    'contract', 'universal_phase11b_calculated_hidden_v1',
    'stage_id', p_stage_id,
    'race_id', v_run.race_id,
    'simulation_run_id', p_simulation_run_id,
    'input_hash_md5', v_input_hash,
    'output_hash_md5', v_output_hash,
    'phase11_manifest_ready', true,
    'official_outputs_persisted', false,
    'phase11_persistence_applied', false,
    'results_published', false
  );
end;
$function$
;
CREATE OR REPLACE FUNCTION public.universal_race_stage_submit_chunked_calculation_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_chunk_count integer, p_input_snapshot jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '120s'
AS $function$
declare v_text text;v_count integer;v_min integer;v_max integer;v_result jsonb;
begin
 if p_chunk_count<1 or p_chunk_count>201 then raise exception 'Invalid submission chunk count'; end if;
 perform 1 from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
 and lease_token=p_lease_token and status='running' and step=10
 and lease_expires_at>clock_timestamp();
 if not found then return jsonb_build_object('status','stale_lease'); end if;
 select string_agg(chunk_text,'' order by chunk_index),count(*),min(chunk_index),max(chunk_index)
 into v_text,v_count,v_min,v_max
 from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 if v_count<>p_chunk_count or v_min<>0 or v_max<>p_chunk_count-1 then
   raise exception 'Incomplete output transfer: % of %',v_count,p_chunk_count;
 end if;
 v_result:=public.universal_race_stage_submit_calculation_v1(
   p_stage_id,p_simulation_run_id,p_input_snapshot,v_text::jsonb
 );
 delete from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 return v_result;
end $function$
;
