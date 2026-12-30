CREATE OR REPLACE FUNCTION public.universal_race_stage_submit_chunked_calculation_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_chunk_count integer, p_input_snapshot jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '120s'
 SET lock_timeout TO '5s'
AS $function$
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
   create temp table ppm_large_submit_state_v1(singleton boolean primary key default true check(singleton),raw json,meta jsonb,frames jsonb,output jsonb,summary jsonb,hash text) on commit drop;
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
   ),raw=null where singleton=true;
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
   update pg_temp.ppm_large_submit_state_v1 set frames=coalesce((select frames from pg_temp.ppm_large_submit_batches_v1 where level=v_level and i=0),'[]'::jsonb) where singleton=true;
   update pg_temp.ppm_large_submit_state_v1 set output=jsonb_set(meta,'{universalResult,replayTimeline,checkpoints}',frames,false),frames=null where singleton=true;
   update pg_temp.ppm_large_submit_state_v1 set hash=md5(output::text) where singleton=true;
   select stage_date::timestamp+make_interval(hours=>coalesce(planned_start_hour_number,12),mins=>coalesce(planned_start_minute,0))
   into v_stage_start from public.race_stages where id=p_stage_id;
   v_input_hash:=md5(p_input_snapshot::text);
   update pg_temp.ppm_large_submit_state_v1 set summary=jsonb_set(jsonb_build_object(
     'calculation_contract','universal_phase11b_calculated_hidden_v1','contractVersion',meta->>'contractVersion',
     'engineKey',meta->>'engineKey','engineVersion',meta->>'engineVersion','raceId',meta->>'raceId','stageId',meta->>'stageId',
     'calculation_status','calculated_hidden','calculated_at_real',clock_timestamp(),'stage_start_game_at',v_stage_start,
     'input_hash_md5',v_input_hash,'output_hash_md5',hash,'output_snapshot','{}'::jsonb,'application_manifest',meta->'applicationManifest',
     'official_outputs_persisted',false,'phase11_persistence_applied',false,'results_published',false,'verification_only',false),
     '{output_snapshot}',output,false) where singleton=true;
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
end $function$
;
CREATE OR REPLACE FUNCTION public.universal_race_stage_fail_safe_step_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_error text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '60s'
AS $function$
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
   if p_error ~ '^universal_race_stage_submit_chunked_(calculation|with_receipt)_v1:' and p_error ~* '(UPDATE|DELETE) requires a WHERE clause' then
      v_reason:='safe_step10_submission_sql_safety_error';
   elsif p_error ~* 'Submission resource budget exceeded' then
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
end $function$
;
