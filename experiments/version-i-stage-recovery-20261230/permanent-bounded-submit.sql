-- General, backwards-compatible worker RPC. Private prebuilt helper retains
-- the deployed Phase 11B submission checks; only summary allocation moves.
create schema if not exists private;
create table if not exists private.race_stage_submission_receipt_v1(
 stage_id uuid not null,simulation_run_id uuid not null,lease_token uuid not null,
 chunk_count integer not null check(chunk_count between 1 and 201),
 receipt jsonb not null,created_at timestamptz not null default clock_timestamp(),
 primary key(stage_id,simulation_run_id,lease_token)
);
alter table private.race_stage_submission_receipt_v1 enable row level security;
revoke all on private.race_stage_submission_receipt_v1 from public,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION private.race_stage_submit_prebuilt_v1(p_stage_id uuid, p_simulation_run_id uuid, p_input_snapshot jsonb, p_universal_result jsonb)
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
  if not exists(select 1 from pg_temp.ppm_large_submit_state_v1 where hash=v_output_hash
       and summary->>'output_hash_md5'=v_output_hash and summary->>'input_hash_md5'=v_input_hash
       and summary->>'stageId'=p_stage_id::text and summary->>'raceId'=v_run.race_id::text) then
    raise exception 'Prebuilt submission summary contract mismatch';
  end if;

  update public.race_stage_simulation_runs
  set input_snapshot_json = p_input_snapshot,
      result_summary_json = (select summary from pg_temp.ppm_large_submit_state_v1),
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
revoke all on function private.race_stage_submit_prebuilt_v1(uuid,uuid,jsonb,jsonb) from public,anon,authenticated,service_role;

create or replace function public.universal_race_stage_submit_chunked_calculation_v1(
 p_stage_id uuid,p_simulation_run_id uuid,p_lease_token uuid,p_chunk_count integer,p_input_snapshot jsonb
) returns jsonb language plpgsql security definer set search_path=public,pg_temp
set statement_timeout='120s' set lock_timeout='5s' as $$
declare v_count integer; v_min integer; v_max integer; v_bytes bigint;
 v_result jsonb; v_receipt_count integer; v_race_id uuid; v_frames integer;
 v_level integer:=0; v_n integer; v_stage_start timestamp; v_input_hash text;
 v_large boolean;
begin
 if p_stage_id is null or p_simulation_run_id is null or p_lease_token is null or p_input_snapshot is null
    or p_chunk_count is null or p_chunk_count<1 or p_chunk_count>201 then
   raise exception 'Invalid submission identity or chunk count';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('phase11b_submit:'||p_stage_id::text,0));
 select receipt,chunk_count into v_result,v_receipt_count from private.race_stage_submission_receipt_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 if found then
   if v_receipt_count<>p_chunk_count or v_result->>'input_hash_md5' is distinct from md5(p_input_snapshot::text) then
     raise exception 'Committed submission receipt does not match request';
   end if;
   return v_result;
 end if;
 perform 1 from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token
   and status='running' and step=10 and lease_expires_at>clock_timestamp() for update;
 if not found then return jsonb_build_object('status','stale_lease'); end if;
 select race_id into v_race_id from public.race_stage_simulation_runs
 where id=p_simulation_run_id and stage_id=p_stage_id;
 if not found then raise exception 'Claimed run missing'; end if;
 select count(*),min(chunk_index),max(chunk_index),coalesce(sum(octet_length(chunk_text)),0)
 into v_count,v_min,v_max,v_bytes
 from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 if v_count<>p_chunk_count or v_min<>0 or v_max<>p_chunk_count-1 then
   raise exception 'Incomplete output transfer: % of %',v_count,p_chunk_count;
 end if;
 if v_bytes>72*1024*1024 then raise exception 'Submission resource budget exceeded: payload bytes %', v_bytes;end if;
 v_large:=v_bytes>12*1024*1024;
 if not v_large then
   select public.universal_race_stage_submit_calculation_v1(p_stage_id,p_simulation_run_id,p_input_snapshot,
       string_agg(chunk_text,'' order by chunk_index)::jsonb) into v_result
   from public.race_safe_checkpoint_transfer_chunks_v1
   where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 else
   -- Limit large DB allocations to one submission at a time. A busy response
   -- is retryable; no payload or lease is consumed by this transaction.
   if not pg_try_advisory_xact_lock(hashtextextended('ppm_large_stage_submit_v1',0)) then
      raise exception 'Large submission busy; retry after current submission';
   end if;
   -- No persistent scratch data or WAL. Names are explicitly pg_temp-qualified
   -- and creation without IF NOT EXISTS fails on a pre-existing object.
   create temp table ppm_large_submit_parts_v1(i integer primary key,frame jsonb not null) on commit drop;
   create temp table ppm_large_submit_batches_v1(level integer,i integer,frames jsonb not null,primary key(level,i)) on commit drop;
   create temp table ppm_large_submit_state_v1(raw json,meta jsonb,frames jsonb,output jsonb,summary jsonb,hash text) on commit drop;
   insert into pg_temp.ppm_large_submit_state_v1(raw)
   select string_agg(chunk_text,'' order by chunk_index)::json
   from public.race_safe_checkpoint_transfer_chunks_v1
   where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
   if not exists(select 1 from pg_temp.ppm_large_submit_state_v1
        where json_typeof(raw)='object' and json_typeof(raw#>'{universalResult,replayTimeline,checkpoints}')='array') then
     raise exception 'Large submission missing replay checkpoint array';
   end if;
   insert into pg_temp.ppm_large_submit_parts_v1(i,frame)
   select ord::int-1,f::jsonb from pg_temp.ppm_large_submit_state_v1 st,
     lateral json_array_elements(st.raw#>'{universalResult,replayTimeline,checkpoints}') with ordinality as x(f,ord);
   get diagnostics v_frames=row_count;
   if v_frames>1000 or exists(select 1 from pg_temp.ppm_large_submit_parts_v1 where pg_column_size(frame)>4*1024*1024) then
     raise exception 'Submission resource budget exceeded: replay frame count or size';
   end if;
   -- The worker serializes ordinary objects with unique keys; preserve all
   -- other subtrees exactly. JSONB final canonical hash is computed below.
   update pg_temp.ppm_large_submit_state_v1 set meta=(
     select jsonb_object_agg(k,case when k='universalResult' then (
       select jsonb_object_agg(uk,case when uk='replayTimeline' then (
         select jsonb_object_agg(tk,case when tk='checkpoints' then '[]'::jsonb else tv::jsonb end) from json_each(uv) t(tk,tv)
       ) else uv::jsonb end) from json_each(v) u(uk,uv)
     ) else v::jsonb end) from json_each(raw) e(k,v)
   ),raw=null;
   if exists(select 1 from pg_temp.ppm_large_submit_state_v1 where octet_length(meta::text)>16*1024*1024) then
      raise exception 'Submission resource budget exceeded: non-frame metadata';
   end if;
   insert into pg_temp.ppm_large_submit_batches_v1(level,i,frames)
   select 0,(f.i/10),jsonb_agg(frame order by f.i) from pg_temp.ppm_large_submit_parts_v1 f group by f.i/10;
   select count(*) into v_n from pg_temp.ppm_large_submit_batches_v1 where level=v_level;
   while v_n>1 loop
     insert into pg_temp.ppm_large_submit_batches_v1(level,i,frames)
     select v_level+1,a.i/2,a.frames||coalesce(b.frames,'[]'::jsonb)
     from pg_temp.ppm_large_submit_batches_v1 a left join pg_temp.ppm_large_submit_batches_v1 b on b.level=v_level and b.i=a.i+1
     where a.level=v_level and a.i%2=0 order by a.i;
     delete from pg_temp.ppm_large_submit_batches_v1 where level=v_level;
     v_level:=v_level+1;
     select count(*) into v_n from pg_temp.ppm_large_submit_batches_v1 where level=v_level;
   end loop;
   update pg_temp.ppm_large_submit_state_v1 set frames=coalesce((select frames from pg_temp.ppm_large_submit_batches_v1 where level=v_level and i=0),'[]'::jsonb);
   update pg_temp.ppm_large_submit_state_v1 set output=jsonb_set(meta,'{universalResult,replayTimeline,checkpoints}',frames,false),frames=null;
   update pg_temp.ppm_large_submit_state_v1 set hash=md5(output::text);
   select stage_date::timestamp+make_interval(hours=>coalesce(planned_start_hour_number,12),mins=>coalesce(planned_start_minute,0))
   into v_stage_start from public.race_stages where id=p_stage_id;
   v_input_hash:=md5(p_input_snapshot::text);
   update pg_temp.ppm_large_submit_state_v1 set summary=jsonb_set(jsonb_build_object(
     'calculation_contract','universal_phase11b_calculated_hidden_v1','contractVersion',meta->>'contractVersion',
     'engineKey',meta->>'engineKey','engineVersion',meta->>'engineVersion','raceId',meta->>'raceId','stageId',meta->>'stageId',
     'calculation_status','calculated_hidden','calculated_at_real',clock_timestamp(),'stage_start_game_at',v_stage_start,
     'input_hash_md5',v_input_hash,'output_hash_md5',hash,'output_snapshot','{}'::jsonb,'application_manifest',meta->'applicationManifest',
     'official_outputs_persisted',false,'phase11_persistence_applied',false,'results_published',false,'verification_only',false),
     '{output_snapshot}',output,false);
   select private.race_stage_submit_prebuilt_v1(p_stage_id,p_simulation_run_id,p_input_snapshot,output)
     into v_result from pg_temp.ppm_large_submit_state_v1;
   drop table pg_temp.ppm_large_submit_batches_v1,pg_temp.ppm_large_submit_parts_v1,pg_temp.ppm_large_submit_state_v1;
 end if;
 if v_result->>'status' is distinct from 'calculated_hidden' or
    v_result->>'stage_id' is distinct from p_stage_id::text or
    v_result->>'simulation_run_id' is distinct from p_simulation_run_id::text or
    v_result->>'race_id' is distinct from v_race_id::text or
    v_result->>'phase11_manifest_ready' is distinct from 'true' or
    v_result->>'results_published' is distinct from 'false' or
    v_result->>'official_outputs_persisted' is distinct from 'false' or
    v_result->>'input_hash_md5' is null or v_result->>'output_hash_md5' is null then
   raise exception 'Hidden submission receipt contract rejected';
 end if;
 insert into private.race_stage_submission_receipt_v1(stage_id,simulation_run_id,lease_token,chunk_count,receipt)
 values(p_stage_id,p_simulation_run_id,p_lease_token,p_chunk_count,v_result);
 -- Close successful safe lease atomically with the actual result and receipt.
 -- The old worker's follow-up complete RPC is harmless (stale lease).
 if (public.universal_race_stage_complete_safe_mode_v2(p_stage_id,p_simulation_run_id,p_lease_token)->>'status') is distinct from 'completed' then
   raise exception 'Committed submission could not complete its safe lease';
 end if;
 delete from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 return v_result;
end $$;
revoke all on function public.universal_race_stage_submit_chunked_calculation_v1(uuid,uuid,uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function public.universal_race_stage_submit_chunked_calculation_v1(uuid,uuid,uuid,integer,jsonb) to service_role;
