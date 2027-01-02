SET LOCAL lock_timeout='1250ms';
SET LOCAL statement_timeout='10s';
DO $guard$
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
    OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm_large_stage_submit_v1',0)) THEN RAISE EXCEPTION 'Race or background worker busy';END IF;
 IF EXISTS(SELECT FROM public.race_stage_safe_calculation_v1 WHERE step>=10 AND (status IN ('pending','running') OR lease_expires_at>clock_timestamp()))
    OR EXISTS(SELECT FROM ppm_race_output_private.uploads WHERE state IN ('uploading','sealed'))
    OR (SELECT enabled FROM ppm_race_output_private.control WHERE id) IS DISTINCT FROM true
    THEN RAISE EXCEPTION 'Race upload active or page storage unavailable'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='ppm_race_output_private.canonical_hash(uuid,uuid,jsonb,integer)'::regprocedure) IS DISTINCT FROM 'ccdb747674fcfcac4a590c8dd8bb14bc' THEN RAISE EXCEPTION 'Changed dependency canonical_hash'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_submit_chunked_calculation_v1(uuid,uuid,uuid,integer,jsonb)'::regprocedure) IS DISTINCT FROM 'ada9ff90cc0be766f1307ec82987bf2a' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_submit_chunked_calculation_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='ppm_race_output_private.commit_hidden(uuid,uuid,uuid,jsonb,jsonb)'::regprocedure) IS DISTINCT FROM 'c6858baa6b41f192466edc5239b05723' THEN RAISE EXCEPTION 'Changed dependency commit_hidden'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_complete_safe_mode_v2(uuid,uuid,uuid)'::regprocedure) IS DISTINCT FROM '1e4d95634f47dbc84a1cd2b29d91c4e4' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_complete_safe_mode_v2'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_submit_pages_v1(uuid,uuid,uuid,text,jsonb)'::regprocedure) IS DISTINCT FROM '7ca9ce795520e2dd0b8f489e51bc1bf2' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_submit_pages_v1'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION ppm_race_output_private.canonical_hash(p_stage uuid, p_run uuid, p_meta jsonb, p_count integer)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
 SET work_mem TO '2MB'
AS $function$
DECLARE marker text; template text; needle text; pos integer; prefix text; suffix text; answer text; actual integer; lo integer; hi integer;
BEGIN
 marker:='ppm_replay_page_placeholder_'||gen_random_uuid()::text;
 needle:=to_jsonb(marker)::text;
 template:=jsonb_set(p_meta,'{universalResult,replayTimeline,checkpoints}',to_jsonb(marker),false)::text;
 pos:=strpos(template,needle);
 IF pos=0 OR strpos(substring(template from pos+length(needle)),needle)>0 THEN RAISE EXCEPTION 'Invalid canonical replay marker'; END IF;
 prefix:=left(template,pos-1)||'[';
 suffix:=']'||substring(template from pos+length(needle));
 template:=NULL;
 IF p_count BETWEEN 2 AND 1000 THEN
   -- The (stage,run,index) primary key permits an ordered scan before
   -- detoasting. Retain the explicit aggregate order even with another plan.
   SELECT md5(string_agg(CASE WHEN frame_index=0 THEN prefix||frame::text
                              WHEN frame_index=p_count-1 THEN frame::text||suffix
                              ELSE frame::text END,', ' ORDER BY frame_index)),
          count(*)::int,min(frame_index),max(frame_index)
   INTO answer,actual,lo,hi
   FROM ppm_race_output_private.frames WHERE stage_id=p_stage AND simulation_run_id=p_run;
   IF actual<>p_count OR lo IS DISTINCT FROM 0 OR hi IS DISTINCT FROM p_count-1
     OR answer IS NULL THEN RAISE EXCEPTION 'Invalid canonical replay frame range';END IF;
   RETURN answer;
 END IF;
 SELECT md5(string_agg(piece,'' ORDER BY ord)) INTO answer
 FROM (
   SELECT -1 AS ord,prefix AS piece
   UNION ALL
   SELECT frame_index,CASE WHEN frame_index=0 THEN '' ELSE ', ' END||frame::text
      FROM ppm_race_output_private.frames WHERE stage_id=p_stage AND simulation_run_id=p_run
   UNION ALL SELECT p_count,suffix
 ) parts;
 RETURN answer;
END $function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_submit_chunked_calculation_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_chunk_count integer, p_input_snapshot jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '120s'
 SET lock_timeout TO '2s'
 SET work_mem TO '2MB'
AS $function$
declare v_count integer; v_min integer; v_max integer; v_bytes bigint;
 v_result jsonb; v_receipt_count integer; v_race_id uuid; v_frames integer;
 v_level integer:=0; v_n integer;
 v_large boolean; v_paged boolean:=false;
 v_raw text; v_arr json; v_marker text; v_header text; v_meta jsonb;
 v_canonical bigint; v_ok boolean; v_seal jsonb;
begin
  PERFORM pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));

 if p_stage_id is null or p_simulation_run_id is null or p_lease_token is null or p_input_snapshot is null
    or p_chunk_count is null or p_chunk_count<1 or p_chunk_count>201 then
   raise exception 'Invalid submission identity or chunk count';
 end if;
 perform pg_advisory_xact_lock(hashtextextended('phase11b_submit:'||p_stage_id::text,0));
 -- Never let an old worker replace an in-progress immutable paged upload.
 IF EXISTS(SELECT FROM ppm_race_output_private.uploads WHERE stage_id=p_stage_id AND simulation_run_id=p_simulation_run_id AND state IN('uploading','sealed')) THEN
   RAISE EXCEPTION 'Paged upload in progress; resume with paged worker';
 END IF;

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
 elsif coalesce((select enabled from ppm_race_output_private.control where id),false) then
   -- The deployed worker can fall back to chunks for a header >3.5 MiB.
   -- Keep its request and receipt contract. Route the replay into the same
   -- locked page store as native paged uploads, in this single transaction.
   if not pg_try_advisory_xact_lock(hashtextextended('ppm_large_stage_submit_v1',0)) then
      raise exception 'Large submission busy; retry after current submission';
   end if;
   if exists(select from public.race_stage_authoritative_runs where stage_id=p_stage_id)
      or not exists(select from public.race_stage_simulation_runs r where r.id=p_simulation_run_id
       and r.stage_id=p_stage_id and r.engine_version='race_engine_ts_v1'
       and r.simulation_mode='deterministic_road_race_v1' and r.status in ('running','failed')
       and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1')
   then raise exception 'Large paged submission requires an uncommitted claim'; end if;
   select string_agg(chunk_text,'' order by chunk_index) into v_raw
     from public.race_safe_checkpoint_transfer_chunks_v1
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
   if octet_length(v_raw) is distinct from v_bytes then raise exception 'Output transfer changed'; end if;
   -- Extract with the JSON parser, never by scanning delimiters inside strings.
   -- Only the reduced header and individual frames are converted to JSONB.
   v_arr:=v_raw::json #> '{universalResult,replayTimeline,checkpoints}';
   if json_typeof(v_arr) is distinct from 'array' then raise exception 'Missing output replay array'; end if;
   v_frames:=json_array_length(v_arr);
   if v_frames not between 2 and 1000 then raise exception 'Invalid output frame count'; end if;
   v_marker:=to_jsonb(gen_random_uuid()::text)::text;
   v_header:=replace(v_raw collate "C",v_arr::text,v_marker);
   v_raw:=null;
   if octet_length(v_header)<>v_bytes-octet_length(v_arr::text)+octet_length(v_marker)
      or octet_length(v_header)>16*1024*1024+octet_length(v_marker) then
     raise exception 'Ambiguous or oversized output header';
   end if;
   v_meta:=v_header::jsonb;
   v_header:=null;
   if (v_meta#>'{universalResult,replayTimeline,checkpoints}') is distinct from v_marker::jsonb then
     raise exception 'Invalid output frame path';
   end if;
   v_meta:=jsonb_set(v_meta,'{universalResult,replayTimeline,checkpoints}','[]'::jsonb,false);
   if octet_length(v_meta::text)>16*1024*1024 then raise exception 'Submission resource budget exceeded: non-frame metadata'; end if;
   insert into ppm_race_output_private.uploads(stage_id,simulation_run_id,lease_token,input_snapshot,metadata,frame_count)
    values(p_stage_id,p_simulation_run_id,p_lease_token,p_input_snapshot,v_meta,v_frames);
   insert into ppm_race_output_private.frames(stage_id,simulation_run_id,frame_index,frame)
     select p_stage_id,p_simulation_run_id,(ord-1)::integer,value::jsonb
     from json_array_elements(v_arr) with ordinality as j(value,ord);
   get diagnostics v_n=row_count;
   v_arr:=null;
   if v_n<>v_frames then raise exception 'Incomplete output frame transfer';end if;
   select bool_and((frame->'checkpointIndex') is not distinct from to_jsonb(frame_index)
                     and octet_length(frame::text)<=1536*1024),
          sum(octet_length(frame::text)+2)-2
     into v_ok,v_canonical
     from ppm_race_output_private.frames where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
   if v_ok is distinct from true or v_canonical is null or v_canonical+octet_length(v_meta::text)>96*1024*1024 then
      raise exception 'Invalid frame identity, size or replay byte count';
   end if;
   v_meta:=null;
   update ppm_race_output_private.uploads
     set next_index=v_frames,canonical_bytes=v_canonical,updated_at=clock_timestamp()
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token and state='uploading';
   if not found then raise exception 'Large page ownership changed';end if;
   -- Reuse the production seal, hash, validation, source checks and lease closure.
   v_seal:=public.universal_race_stage_submit_pages_v1(p_stage_id,p_simulation_run_id,p_lease_token,'seal','{}'::jsonb);
   if v_seal->>'status' is distinct from 'sealed' or v_seal->>'output_hash_md5' is null then raise exception 'Large page seal rejected';end if;
   v_result:=public.universal_race_stage_submit_pages_v1(p_stage_id,p_simulation_run_id,p_lease_token,'finalize','{}'::jsonb);
   if v_result->>'output_hash_md5' is distinct from v_seal->>'output_hash_md5' then raise exception 'Large page hash differs';end if;
   v_paged:=true;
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
   create temp table ppm_large_submit_state_v1(singleton boolean primary key default true check(singleton),raw json,meta jsonb) on commit drop;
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
   drop table pg_temp.ppm_large_submit_parts_v1;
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
   -- Pass one canonical output value to the pinned validator. Do not write
   -- another full frame/output/summary copy to a temporary table. Its hash
   -- and hidden publication summary are derived from that same validated value.
   select private.race_stage_submit_large_validated_v2(
       p_stage_id,p_simulation_run_id,p_input_snapshot,
       jsonb_set(st.meta,'{universalResult,replayTimeline,checkpoints}',coalesce(b.frames,'[]'::jsonb),false))
     into v_result
     from pg_temp.ppm_large_submit_state_v1 st
     left join pg_temp.ppm_large_submit_batches_v1 b on b.level=v_level and b.i=0
     where st.singleton=true;
   drop table pg_temp.ppm_large_submit_batches_v1,pg_temp.ppm_large_submit_state_v1;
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
 if not v_paged then
  if (public.universal_race_stage_complete_safe_mode_v2(p_stage_id,p_simulation_run_id,p_lease_token)->>'status') is distinct from 'completed' then
   raise exception 'Committed submission could not complete its safe lease';
  end if;
 end if;
 delete from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 return v_result;
end $function$;
