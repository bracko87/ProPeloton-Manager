SET LOCAL lock_timeout='1250ms';
SET LOCAL statement_timeout='10s';
DO $guard$
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
    OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm_large_stage_submit_v1',0)) THEN RAISE EXCEPTION 'Race or background worker busy';END IF;
 IF EXISTS(SELECT FROM public.race_stage_safe_calculation_v1 WHERE status='running' OR lease_expires_at>clock_timestamp()
       OR (status='pending' AND (lease_token IS NOT NULL OR checkpoint_json ? 'recoveryLease' OR checkpoint_json ? 'step9PageProtocolV1')))
    OR EXISTS(SELECT FROM ppm_race_norm_internal.ppm_race_normalize_progress_v1)
    OR EXISTS(SELECT FROM ppm_race_enrich_internal.progress)
    OR EXISTS(SELECT FROM ppm_race_output_private.uploads WHERE state IN ('uploading','sealed'))
    OR (SELECT enabled FROM ppm_race_output_private.control WHERE id) IS DISTINCT FROM true
    THEN RAISE EXCEPTION 'Race upload active or page storage unavailable'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.race_recovery_v1(uuid,uuid,uuid,text,jsonb)'::regprocedure) IS DISTINCT FROM '8e3ae8eed0ae6a61a92ffe58c23179e5' THEN RAISE EXCEPTION 'Changed dependency race_recovery_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure) IS DISTINCT FROM '968fa8296446cc34ede3d07b7bdd1160' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_claim_safe_step_v2'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_finalize_checkpoint_chunks_v1(uuid,uuid,uuid,integer,integer,text)'::regprocedure) IS DISTINCT FROM '563ac6f4554579c4df88ad3daab23a4c' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_finalize_checkpoint_chunks_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_prepare_checkpoint_shards_v1(uuid)'::regprocedure) IS DISTINCT FROM 'ac9fa32071d2c601374b343884168ccf' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_prepare_checkpoint_shards_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_save_safe_step_v2(uuid,uuid,uuid,integer,text,text)'::regprocedure) IS DISTINCT FROM '6d43c2d8c5dc116c2cae6c14a0a82a98' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_save_safe_step_v2'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.universal_race_stage_write_checkpoint_chunk_v1(uuid,uuid,uuid,integer,text)'::regprocedure) IS DISTINCT FROM 'e597127b16533fc27b019b58427fadd3' THEN RAISE EXCEPTION 'Changed dependency universal_race_stage_write_checkpoint_chunk_v1'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION public.race_recovery_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'pg_temp'
 SET lock_timeout TO '2s'
 SET work_mem TO '2MB'
AS $function$
declare
 x public.race_stage_safe_calculation_v1%rowtype;
 sh public.race_safe_checkpoint_shards_v1%rowtype;
 cp jsonb; result jsonb; changes jsonb;
 candidate text; marker text; previous_second int; next_second int; n int;
 cursor_value int; page_count int; page_bytes bigint; page_frames jsonb; prior jsonb;
 progress_row ppm_race_norm_internal.ppm_race_normalize_progress_v1%rowtype;
 paged boolean := false;
 ep ppm_race_enrich_internal.progress%rowtype;
 bytes integer; meta jsonb; timeline json; frames json; tmeta jsonb;
  probe_text text; header_text text; duplicate_branch boolean; full_doc jsonb;

begin
  PERFORM pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));

 select * into x from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
   and checkpoint_json->>'step9PageProtocolV1' is distinct from 'true'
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
 -- A staged enrichment never modifies the original checkpoint until both
 -- passes commit. The same row/parent/authoritative fences above own every RPC.
 if x.step=8 and x.checkpoint_json->>'enrichPages'='true' then
   select * into ep from ppm_race_enrich_internal.progress where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id for update;
   if p_action='enrich_fallback' then
     if ep.frame_count is null or ep.source_md5 is distinct from md5(x.checkpoint_text) then raise exception 'Changed enrichment source';end if;
     delete from ppm_race_enrich_internal.progress where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
     update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
       checkpoint_json=(checkpoint_json-array['recoveryLease','enrichPages'])||'{"enrichDisabled":true}'::jsonb,
       step_attempt_count=0,updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
     return jsonb_build_object('status','enrich_fallback');
   end if;
   if p_action='read' then
     if ep.frame_count is null then
  meta:=null;
  bytes:=octet_length(x.checkpoint_text);
  if bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
  -- Extract the exact array using the native JSON parser. Reparse only the
  -- reduced header. The fast path must remove exactly one literal match.
  frames:=x.checkpoint_text::json #> '{replayTimeline,checkpoints}';
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint';end if;
  if octet_length(frames::text)>65536 then
    probe_text:=to_jsonb(gen_random_uuid()::text)::text;
    header_text:=replace(x.checkpoint_text collate "C",frames::text,probe_text);
    if octet_length(header_text)=bytes-octet_length(frames::text)+octet_length(probe_text)
       and octet_length(header_text)<=12582912 then
      meta:=header_text::jsonb;
      if meta #> '{replayTimeline,checkpoints}' = probe_text::jsonb then
        meta:=jsonb_set(meta,'{replayTimeline,checkpoints}','[]');
      else meta:=null;end if;
    end if;
    header_text:=null;
  end if;
  if meta is null then
  -- Limit a fallback to small inputs or to the previous unambiguous,
  -- structurally parsed path. Never join a complete large JSONB replay.
  frames:=null;
  select count(*) filter(where k='replayTimeline')>1,
      (array_agg(v) filter(where k='replayTimeline'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'replayTimeline'),'{}'::jsonb)
    into duplicate_branch,timeline,meta
    from json_each(x.checkpoint_text::json) with ordinality as j(k,v,ord);
  if not duplicate_branch then
    select count(*) filter(where k='checkpoints')>1,
      (array_agg(v) filter(where k='checkpoints'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'checkpoints'),'{}'::jsonb)
      into duplicate_branch,frames,tmeta
      from json_each(timeline) with ordinality as j(k,v,ord);
    timeline:=null;
  end if;
  if duplicate_branch then
    if bytes>2097152 then raise exception using errcode='22023',message='PPM_NONCANONICAL_CHECKPOINT_REQUIRES_REVIEW'; end if;
    full_doc:=x.checkpoint_text::jsonb;
    meta:=jsonb_set(full_doc,'{replayTimeline,checkpoints}','[]');
    frames:=(full_doc#>'{replayTimeline,checkpoints}')::json;
  else
    meta:=meta||jsonb_build_object('replayTimeline',tmeta||'{"checkpoints":[]}'::jsonb);
  end if;
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint'; end if;
  end if;
  cp:=meta; meta:=null;

       if cp->>'selectedEngineLaneV1' is distinct from 'v1_terrain_i'
          or cp->>'selectedEngineSourceCommit' is distinct from 'fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
          or cp->>'terrainPilotRunId' is distinct from p_simulation_run_id::text
          or cp->>'step8Substage' not in ('riders','teams')
          or coalesce((cp->>'step8FrameCursor')::int,0)<>0
          or jsonb_typeof(cp#>'{replayTimeline,checkpoints}') is distinct from 'array'
          or jsonb_typeof(cp->'phase10Incidents') is distinct from 'object'
          or jsonb_typeof(cp->'finishResolution') is distinct from 'object'
       then raise exception 'Unsupported step8 checkpoint';end if;
       n:=json_array_length(frames);
       if n not between 1 and 2000 or octet_length(cp::text)>4000000 then
         update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
           checkpoint_json=(checkpoint_json-array['recoveryLease','enrichPages'])||'{"enrichDisabled":true}'::jsonb,
           step_attempt_count=0,updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
         return jsonb_build_object('status','enrich_fallback');
       end if;
       insert into ppm_race_enrich_internal.progress values(p_stage_id,p_simulation_run_id,md5(x.checkpoint_text),
         cp,n,cp->>'step8Substage',0)
         returning * into ep;
       
       insert into ppm_race_enrich_internal.frames
         select p_stage_id,p_simulation_run_id,ord-1,f::jsonb from json_array_elements(frames) with ordinality a(f,ord);
       frames:=null;
       if exists(select from ppm_race_enrich_internal.frames f where f.stage_id=p_stage_id and f.simulation_run_id=p_simulation_run_id
          and (jsonb_typeof(f.frame_json) is distinct from 'object' or (f.frame_json->>'checkpointIndex')::int is distinct from f.frame_index
          or octet_length(f.frame_json::text)>1500000))
       then
         delete from ppm_race_enrich_internal.progress where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
         update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
           checkpoint_json=(checkpoint_json-array['recoveryLease','enrichPages'])||'{"enrichDisabled":true}'::jsonb,
           step_attempt_count=0,updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
         return jsonb_build_object('status','enrich_fallback');
       end if;
     end if;
     return jsonb_build_object('status','ready','step',8,'race',x.race_id,'enrichPages',true,'checkpoint',ep.checkpoint_meta,
          'frames',ep.frame_count,'attempt',x.step_attempt_count);
   end if;
   if ep.frame_count is null then raise exception 'Uninitialized enrichment';end if;
   if p_action='enrich_page_read' then
     if ep.phase='finalize' then return jsonb_build_object('status','complete');end if;
     if ep.phase='teams' and ep.next_index>0 then
       select jsonb_build_object('riderStates',coalesce(
          (select jsonb_agg(jsonb_build_object('riderId',r->'riderId','displayCode',r->'displayCode') order by ord)
           from jsonb_array_elements(case when jsonb_typeof(f.frame_json->'riderStates')='array' then f.frame_json->'riderStates' else '[]'::jsonb end) with ordinality a(r,ord)), '[]'::jsonb))
        into prior from ppm_race_enrich_internal.frames f where f.stage_id=p_stage_id and f.simulation_run_id=p_simulation_run_id and f.frame_index=ep.next_index-1;
       if prior is null then raise exception 'Missing enrichment predecessor';end if;
     end if;
     with sized as materialized (
       select frame_index,frame_json,octet_length(frame_json::text)+1 bytes
       from ppm_race_enrich_internal.frames where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
         and frame_index>=ep.next_index and frame_index<least(ep.next_index+8,ep.frame_count)
     ), running as (select *,sum(sized.bytes) over(order by frame_index) total from sized)
     select jsonb_agg(frame_json order by frame_index),count(*) into page_frames,page_count from running
       where total+coalesce(octet_length(prior::text),0)<=1500000;
     if page_count<1 then return jsonb_build_object('status','enrich_oversize');end if;
     if (select count(*) from ppm_race_enrich_internal.frames where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
         and frame_index>=ep.next_index and frame_index<ep.next_index+page_count)<>page_count then raise exception 'Missing or oversized enrichment page';end if;
     return jsonb_build_object('status','page','phase',ep.phase,'start',ep.next_index,'frames',page_frames,'previous',prior);
   elsif p_action='enrich_page_commit' then
     page_frames:=p_data->'frames';
     if ep.phase='finalize' or p_data->>'phase' is distinct from ep.phase
       or (p_data->>'start')::int is distinct from ep.next_index
       or jsonb_typeof(page_frames) is distinct from 'array'
       or octet_length(page_frames::text)>2000000 then raise exception 'Invalid enrichment page';end if;
     page_count:=jsonb_array_length(page_frames);
     if page_count not between 1 and 8 or ep.next_index+page_count>ep.frame_count then raise exception 'Invalid enrichment count';end if;
     if exists(select from jsonb_array_elements(page_frames) with ordinality a(f,ord)
       left join ppm_race_enrich_internal.frames old on old.stage_id=p_stage_id and old.simulation_run_id=p_simulation_run_id
         and old.frame_index=ep.next_index+ord-1
       where old.frame_json is null or jsonb_typeof(f) is distinct from 'object'
         or (f->>'checkpointIndex')::int is distinct from old.frame_index
         or (case when ep.phase='riders' then f-array['activeCommands','riderStates'] else f-array['teamStates','commentary'] end)
         is distinct from (case when ep.phase='riders' then old.frame_json-array['activeCommands','riderStates'] else old.frame_json-array['teamStates','commentary'] end)
         or (ep.phase='riders' and (
           jsonb_typeof(f->'riderStates') is distinct from jsonb_typeof(old.frame_json->'riderStates')
           or (select jsonb_agg(r-array['teamId','readinessScore','liveEnergyPercent','condition'] order by i)
               from jsonb_array_elements(case when jsonb_typeof(f->'riderStates')='array' then f->'riderStates' else '[]'::jsonb end) with ordinality b(r,i))
              is distinct from (select jsonb_agg(r-array['teamId','readinessScore','liveEnergyPercent','condition'] order by i)
               from jsonb_array_elements(case when jsonb_typeof(old.frame_json->'riderStates')='array' then old.frame_json->'riderStates' else '[]'::jsonb end) with ordinality b(r,i))
         ))) then raise exception 'Unexpected enrichment changes';end if;
     update ppm_race_enrich_internal.frames old set frame_json=a.f from jsonb_array_elements(page_frames) with ordinality a(f,ord)
       where old.stage_id=p_stage_id and old.simulation_run_id=p_simulation_run_id and old.frame_index=ep.next_index+ord-1;
     cursor_value:=ep.next_index+page_count;
     update ppm_race_enrich_internal.progress set
       phase=case when cursor_value=ep.frame_count then case ep.phase when 'riders' then 'teams' else 'finalize' end else ep.phase end,
       next_index=case when cursor_value=ep.frame_count then 0 else cursor_value end
       where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id returning * into ep;
     update public.race_stage_safe_calculation_v1 set lease_expires_at=clock_timestamp()+interval '90 seconds',
       step_attempt_count=1,updated_at=clock_timestamp() where stage_id=p_stage_id;
     update public.race_stage_simulation_runs set result_summary_json=result_summary_json||
       jsonb_build_object('safe_checkpoint_progress_at',clock_timestamp()) where id=p_simulation_run_id;
     return jsonb_build_object('status','page_saved','phase',ep.phase,'next',ep.next_index);
   elsif p_action='enrich_yield' then
     if ep.phase='finalize' then raise exception 'Finish instead of yield';end if;
     update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
       checkpoint_json=checkpoint_json-'recoveryLease',step_attempt_count=1,updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
     return jsonb_build_object('status','page_yielded','phase',ep.phase,'next',ep.next_index);
   elsif p_action='enrich_finish' then
     if ep.phase<>'finalize' or ep.source_md5 is distinct from md5(x.checkpoint_text) then raise exception 'Incomplete or changed enrichment source';end if;
     cp:=jsonb_set(jsonb_set(ep.checkpoint_meta,'{step8Substage}','"finalize"'),'{step8FrameCursor}','0');

     if (cp#>'{replayTimeline,checkpoints}') is distinct from '[]'::jsonb then
       raise exception 'Checkpoint metadata must have an empty frame array';end if;
     probe_text:=to_jsonb(gen_random_uuid()::text)::text;
     header_text:=jsonb_set(cp,'{replayTimeline,checkpoints}',probe_text::jsonb)::text;
     if octet_length(header_text)-octet_length(replace(header_text collate "C",probe_text,''))<>octet_length(probe_text)
       then raise exception 'Invalid replay placeholder';end if;
     -- Bound the allocation before aggregating. An initial summation traverses
     -- only the selected run and avoids an unbounded outlier at finalization.
     select count(*),coalesce(sum(octet_length(frame_json::text)+2),0) into n,page_bytes
       from ppm_race_enrich_internal.frames where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and frame_index>=0 and frame_index<ep.frame_count;
     if n<1 or n<>ep.frame_count then raise exception 'Incomplete replay frames';end if;
     if page_bytes+octet_length(header_text)-octet_length(probe_text)>100663296 then
       raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
     select string_agg(piece,'' order by idx) into candidate from (
       select -1 idx,split_part(header_text,probe_text,1)||'[' piece
       union all
       select frame_index,case when frame_index=0 then frame_json::text else ', '||frame_json::text end
         from ppm_race_enrich_internal.frames where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and frame_index>=0 and frame_index<ep.frame_count
       union all
       select ep.frame_count,']'||split_part(header_text,probe_text,2)
     ) assembled;
     if octet_length(candidate)<>page_bytes+octet_length(header_text)-octet_length(probe_text)
       then raise exception 'Checkpoint byte count mismatch';end if;
     result:=public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,8,candidate,'safe_mode_step_8_enrichment_complete');
     if result->>'status' is distinct from 'saved' then raise exception 'Enrichment save rejected';end if;
     delete from ppm_race_enrich_internal.progress where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
     insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
       values(p_stage_id,x.race_id,p_simulation_run_id,'auto_checkpoint_recovery','enrich_finish',result);
     return result;
   else raise exception 'Unsupported enrichment action';end if;
 end if;
 if p_action='read' then
   return jsonb_build_object('status','ready','step',x.step,'race',x.race_id,
      'source',case when x.step=8 then x.checkpoint_text end,
      'cursor',x.checkpoint_json->>'incidentCursor','attempt',x.step_attempt_count,
      'normalizePages',x.step=9 and exists(select from public.race_safe_checkpoint_shards_v1 h
       where h.stage_id=p_stage_id and h.simulation_run_id=p_simulation_run_id
       and not (h.checkpoint_meta ? 'step9ReplayCursor')));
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
   select count(*),sum(octet_length(chunk_text)),min(chunk_index),max(chunk_index)
     into n,page_bytes,cursor_value,page_count from public.race_safe_checkpoint_transfer_chunks_v1
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
   if n not between 1 and 201 or n is distinct from (p_data->>'count')::int or cursor_value<>0 or page_count<>n-1 then
     raise exception 'Incomplete transfer';end if;
   if page_bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB'; end if;
   select string_agg(chunk_text,'' order by chunk_index) into candidate
     from public.race_safe_checkpoint_transfer_chunks_v1 where stage_id=p_stage_id
     and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
  meta:=null;
  bytes:=octet_length(candidate);
  if bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
  -- Extract the exact array using the native JSON parser. Reparse only the
  -- reduced header. The fast path must remove exactly one literal match.
  frames:=candidate::json #> '{replayTimeline,checkpoints}';
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint';end if;
  if octet_length(frames::text)>65536 then
    probe_text:=to_jsonb(gen_random_uuid()::text)::text;
    header_text:=replace(candidate collate "C",frames::text,probe_text);
    if octet_length(header_text)=bytes-octet_length(frames::text)+octet_length(probe_text)
       and octet_length(header_text)<=12582912 then
      meta:=header_text::jsonb;
      if meta #> '{replayTimeline,checkpoints}' = probe_text::jsonb then
        meta:=jsonb_set(meta,'{replayTimeline,checkpoints}','[]');
      else meta:=null;end if;
    end if;
    header_text:=null;
  end if;
  if meta is null then
  -- Limit a fallback to small inputs or to the previous unambiguous,
  -- structurally parsed path. Never join a complete large JSONB replay.
  frames:=null;
  select count(*) filter(where k='replayTimeline')>1,
      (array_agg(v) filter(where k='replayTimeline'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'replayTimeline'),'{}'::jsonb)
    into duplicate_branch,timeline,meta
    from json_each(candidate::json) with ordinality as j(k,v,ord);
  if not duplicate_branch then
    select count(*) filter(where k='checkpoints')>1,
      (array_agg(v) filter(where k='checkpoints'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'checkpoints'),'{}'::jsonb)
      into duplicate_branch,frames,tmeta
      from json_each(timeline) with ordinality as j(k,v,ord);
    timeline:=null;
  end if;
  if duplicate_branch then
    if bytes>2097152 then raise exception using errcode='22023',message='PPM_NONCANONICAL_CHECKPOINT_REQUIRES_REVIEW'; end if;
    full_doc:=candidate::jsonb;
    meta:=jsonb_set(full_doc,'{replayTimeline,checkpoints}','[]');
    frames:=(full_doc#>'{replayTimeline,checkpoints}')::json;
  else
    meta:=meta||jsonb_build_object('replayTimeline',tmeta||'{"checkpoints":[]}'::jsonb);
  end if;
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint'; end if;
  end if;
  cp:=meta; meta:=null;

   -- Cast all frames even when comparing only the header, so invalid JSONB
   -- numeric and Unicode input still fails before any state is committed.
   select count(f::jsonb) into page_count from json_array_elements(frames) j(f);
   frames:=null;
   if cp->>'step8Substage' is distinct from 'riders'
     or (cp-array['step8Substage','phase10Incidents','finishResolution','replayTimeline']) is distinct from
        (x.checkpoint_text::jsonb-array['baseReplayTimeline','baseFinishResolution'])
     or jsonb_typeof(cp->'phase10Incidents') is distinct from 'object'
     or jsonb_array_length(cp#>'{finishResolution,classification}') is distinct from jsonb_array_length(cp#>'{sourceInput,riders}')
     or page_count<1
   then raise exception 'Incident checkpoint mismatch';end if;
   -- Same locked row, checked manifest and validated text. Reuse it instead
   -- of allocating a second copy in the general chunk finalizer.
   result:=public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,8,candidate,'safe_mode_step_8_incidents_complete');
   if result->>'status'='saved' then
     delete from public.race_safe_checkpoint_transfer_chunks_v1 where stage_id=p_stage_id
       and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
   end if;
 elsif p_action in ('normalize_page_read','normalize_page_commit','normalize_pages_yield','normalize_pages_finish') and x.step=9 then
   select * into strict sh from public.race_safe_checkpoint_shards_v1
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id for update;
   if sh.frame_count<1 or sh.checkpoint_meta ? 'step9ReplayCursor' then
     raise exception 'Unsupported normalization source';
   end if;
   select * into progress_row from ppm_race_norm_internal.ppm_race_normalize_progress_v1
     where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
   cursor_value:=coalesce(progress_row.next_index,0);
   if progress_row.frame_count is not null and progress_row.frame_count<>sh.frame_count
     then raise exception 'Normalization source changed';end if;
   if p_action='normalize_page_read' then
     if cursor_value=sh.frame_count then return jsonb_build_object('status','complete');end if;
     -- Bound all page reads before serializing; the predecessor needs just two scalar fields per rider.
     with sized as materialized (
       select frame_index,frame_json,octet_length(frame_json::text) as bytes
       from public.race_safe_checkpoint_frames_v1
       where stage_id=p_stage_id and frame_index>=cursor_value and frame_index<least(cursor_value+8,sh.frame_count)
     ), running as (
       select *,sum(sized.bytes+1) over(order by frame_index) as total from sized
     )
     select jsonb_agg(frame_json order by frame_index),count(*),coalesce(sum(running.bytes+1),0)
       into page_frames,page_count,page_bytes from running where total<=1500000;
     if page_count<1 or not exists(select from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index=cursor_value)
        or (select count(*) from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=cursor_value and frame_index<cursor_value+page_count)<>page_count
       then raise exception 'Missing or oversized normalization frame';end if;
     if cursor_value>0 then
       select coalesce((select c.frame_json from ppm_race_norm_internal.ppm_race_normalize_changes_v1 c
         where c.stage_id=p_stage_id and c.simulation_run_id=p_simulation_run_id and c.frame_index=cursor_value-1),
         (select f.frame_json from public.race_safe_checkpoint_frames_v1 f where f.stage_id=p_stage_id and f.frame_index=cursor_value-1)) into prior;
       if prior is null then raise exception 'Missing predecessor';end if;
       prior:=jsonb_build_object('riderStates',coalesce((select jsonb_agg(jsonb_build_object('riderId',r->'riderId','displayCode',r->'displayCode') order by ord)
         from jsonb_array_elements(case when jsonb_typeof(prior->'riderStates')='array' then prior->'riderStates' else '[]'::jsonb end) with ordinality as a(r,ord)),'[]'::jsonb));
     end if;
     if octet_length(prior::text)+page_bytes>2000000 then raise exception 'Oversized normalization page';end if;
     return jsonb_build_object('status','page','start',cursor_value,'frames',page_frames,'previous',prior);
   elsif p_action='normalize_page_commit' then
     page_count:=(p_data->>'count')::int;
     changes:=p_data->'changes';
     if (p_data->>'start')::int is distinct from cursor_value or page_count is null or page_count not between 1 and 8
       or cursor_value+page_count>sh.frame_count or jsonb_typeof(changes) is distinct from 'object'
       or octet_length(changes::text)>2000000 then raise exception 'Invalid normalization page commit';end if;
     if (select count(*) from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=cursor_value and frame_index<cursor_value+page_count)<>page_count
       or exists(select from jsonb_each(changes) c
         left join public.race_safe_checkpoint_frames_v1 f on f.stage_id=p_stage_id and f.frame_index=cursor_value+c.key::int
         where c.key::int not between 0 and page_count-1 or f.frame_index is null
          or jsonb_typeof(c.value) is distinct from 'object'
          or (c.value->>'checkpointId') is distinct from (f.frame_json->>'checkpointId')
          or (c.value-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']) is distinct from
             (f.frame_json-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']))
       then raise exception 'Unexpected normalization page changes';end if;
     if progress_row.frame_count is null then
       insert into ppm_race_norm_internal.ppm_race_normalize_progress_v1(stage_id,simulation_run_id,frame_count,next_index,source_md5)
         values(p_stage_id,p_simulation_run_id,sh.frame_count,0,md5(x.checkpoint_text));
     end if;
     insert into ppm_race_norm_internal.ppm_race_normalize_changes_v1(stage_id,simulation_run_id,frame_index,frame_json)
       select p_stage_id,p_simulation_run_id,cursor_value+c.key::int,c.value from jsonb_each(changes) c;
     update ppm_race_norm_internal.ppm_race_normalize_progress_v1 set next_index=cursor_value+page_count
       where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
     update public.race_stage_safe_calculation_v1 set lease_expires_at=clock_timestamp()+interval '90 seconds',
       step_attempt_count=1,updated_at=clock_timestamp() where stage_id=p_stage_id;
     update public.race_stage_simulation_runs set result_summary_json=result_summary_json||
       jsonb_build_object('safe_checkpoint_progress_at',clock_timestamp()) where id=p_simulation_run_id;
     return jsonb_build_object('status','page_saved','next',cursor_value+page_count);
   elsif p_action='normalize_pages_yield' then
     if cursor_value<1 or cursor_value>=sh.frame_count then raise exception 'Invalid normalization yield';end if;
     update public.race_stage_safe_calculation_v1 set status='pending',lease_token=null,lease_expires_at=null,
       checkpoint_json=checkpoint_json-'recoveryLease',step_attempt_count=1,
       updated_at=clock_timestamp(),last_error=null where stage_id=p_stage_id;
     return jsonb_build_object('status','page_yielded','next',cursor_value);
   else
     if cursor_value<>sh.frame_count or progress_row.source_md5 is distinct from md5(x.checkpoint_text)
       then raise exception 'Incomplete or changed normalization source';end if;
     paged:=true;
   end if;
 end if;
 if paged or (p_action='normalized' and x.step=9) then
   select * into strict sh from public.race_safe_checkpoint_shards_v1 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id for update;
   changes:=case when paged then '{}'::jsonb else p_data->'changes' end;
   if jsonb_typeof(changes) is distinct from 'object' or (not paged and sh.frame_count is distinct from (p_data->>'frames')::int) or sh.frame_count<1
      then raise exception 'Replay count mismatch';end if;
  meta:=null;
  bytes:=octet_length(x.checkpoint_text);
  if bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
  -- Extract the exact array using the native JSON parser. Reparse only the
  -- reduced header. The fast path must remove exactly one literal match.
  frames:=x.checkpoint_text::json #> '{replayTimeline,checkpoints}';
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint';end if;
  if octet_length(frames::text)>65536 then
    probe_text:=to_jsonb(gen_random_uuid()::text)::text;
    header_text:=replace(x.checkpoint_text collate "C",frames::text,probe_text);
    if octet_length(header_text)=bytes-octet_length(frames::text)+octet_length(probe_text)
       and octet_length(header_text)<=12582912 then
      meta:=header_text::jsonb;
      if meta #> '{replayTimeline,checkpoints}' = probe_text::jsonb then
        meta:=jsonb_set(meta,'{replayTimeline,checkpoints}','[]');
      else meta:=null;end if;
    end if;
    header_text:=null;
  end if;
  if meta is null then
  -- Limit a fallback to small inputs or to the previous unambiguous,
  -- structurally parsed path. Never join a complete large JSONB replay.
  frames:=null;
  select count(*) filter(where k='replayTimeline')>1,
      (array_agg(v) filter(where k='replayTimeline'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'replayTimeline'),'{}'::jsonb)
    into duplicate_branch,timeline,meta
    from json_each(x.checkpoint_text::json) with ordinality as j(k,v,ord);
  if not duplicate_branch then
    select count(*) filter(where k='checkpoints')>1,
      (array_agg(v) filter(where k='checkpoints'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'checkpoints'),'{}'::jsonb)
      into duplicate_branch,frames,tmeta
      from json_each(timeline) with ordinality as j(k,v,ord);
    timeline:=null;
  end if;
  if duplicate_branch then
    if bytes>2097152 then raise exception using errcode='22023',message='PPM_NONCANONICAL_CHECKPOINT_REQUIRES_REVIEW'; end if;
    full_doc:=x.checkpoint_text::jsonb;
    meta:=jsonb_set(full_doc,'{replayTimeline,checkpoints}','[]');
    frames:=(full_doc#>'{replayTimeline,checkpoints}')::json;
  else
    meta:=meta||jsonb_build_object('replayTimeline',tmeta||'{"checkpoints":[]}'::jsonb);
  end if;
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint'; end if;
  end if;
  cp:=meta; meta:=null;

   if cp is distinct from sh.checkpoint_meta then raise exception 'Replay source metadata mismatch';end if;
   -- Compare each frame by ordinal. Full join also detects gaps and extras.
   select count(*),bool_or(j.ord is null or f.frame_index is null or j.val::jsonb is distinct from f.frame_json)
     into n,duplicate_branch
     from json_array_elements(frames) with ordinality j(val,ord)
     full join (select frame_index,frame_json from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id) f
     on f.frame_index=(j.ord-1)::integer;
   if n<>sh.frame_count or duplicate_branch then raise exception 'Replay source mismatch';end if;
   frames:=null;
   candidate:=x.checkpoint_text;
   if paged and exists(select from ppm_race_norm_internal.ppm_race_normalize_changes_v1 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id) then
     update public.race_safe_checkpoint_frames_v1 f set frame_json=c.frame_json
       from ppm_race_norm_internal.ppm_race_normalize_changes_v1 c
       where c.stage_id=p_stage_id and c.simulation_run_id=p_simulation_run_id and f.stage_id=c.stage_id and f.frame_index=c.frame_index;
     cp:=sh.checkpoint_meta;

     if (cp#>'{replayTimeline,checkpoints}') is distinct from '[]'::jsonb then
       raise exception 'Checkpoint metadata must have an empty frame array';end if;
     probe_text:=to_jsonb(gen_random_uuid()::text)::text;
     header_text:=jsonb_set(cp,'{replayTimeline,checkpoints}',probe_text::jsonb)::text;
     if octet_length(header_text)-octet_length(replace(header_text collate "C",probe_text,''))<>octet_length(probe_text)
       then raise exception 'Invalid replay placeholder';end if;
     -- Bound the allocation before aggregating. An initial summation traverses
     -- only the selected run and avoids an unbounded outlier at finalization.
     select count(*),coalesce(sum(octet_length(frame_json::text)+2),0) into n,page_bytes
       from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=0 and frame_index<sh.frame_count;
     if n<1 or n<>sh.frame_count then raise exception 'Incomplete replay frames';end if;
     if page_bytes+octet_length(header_text)-octet_length(probe_text)>100663296 then
       raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
     select string_agg(piece,'' order by idx) into candidate from (
       select -1 idx,split_part(header_text,probe_text,1)||'[' piece
       union all
       select frame_index,case when frame_index=0 then frame_json::text else ', '||frame_json::text end
         from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=0 and frame_index<sh.frame_count
       union all
       select sh.frame_count,']'||split_part(header_text,probe_text,2)
     ) assembled;
     if octet_length(candidate)<>page_bytes+octet_length(header_text)-octet_length(probe_text)
       then raise exception 'Checkpoint byte count mismatch';end if;

     update public.race_safe_checkpoint_shards_v1 set checkpoint_bytes=octet_length(candidate) where stage_id=p_stage_id;
   elsif changes<>'{}'::jsonb then
     if exists(select from jsonb_each(changes) c
       left join public.race_safe_checkpoint_frames_v1 old on old.stage_id=p_stage_id and old.frame_index=c.key::int
       where old.frame_index is null or c.key::int not between 0 and n-1 or
       (c.value->>'checkpointId') is distinct from (old.frame_json->>'checkpointId')
       or (c.value-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']) is distinct from
       ((old.frame_json)-array['commentary','groups','gaps','activeCommands','teamStates','riderStates']))
       then raise exception 'Unexpected replay changes'; end if;
     update public.race_safe_checkpoint_frames_v1 f set frame_json=c.value from jsonb_each(changes)c
       where f.stage_id=p_stage_id and f.frame_index=c.key::int;
     cp:=sh.checkpoint_meta;

     if (cp#>'{replayTimeline,checkpoints}') is distinct from '[]'::jsonb then
       raise exception 'Checkpoint metadata must have an empty frame array';end if;
     probe_text:=to_jsonb(gen_random_uuid()::text)::text;
     header_text:=jsonb_set(cp,'{replayTimeline,checkpoints}',probe_text::jsonb)::text;
     if octet_length(header_text)-octet_length(replace(header_text collate "C",probe_text,''))<>octet_length(probe_text)
       then raise exception 'Invalid replay placeholder';end if;
     -- Bound the allocation before aggregating. An initial summation traverses
     -- only the selected run and avoids an unbounded outlier at finalization.
     select count(*),coalesce(sum(octet_length(frame_json::text)+2),0) into n,page_bytes
       from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=0 and frame_index<sh.frame_count;
     if n<1 or n<>sh.frame_count then raise exception 'Incomplete replay frames';end if;
     if page_bytes+octet_length(header_text)-octet_length(probe_text)>100663296 then
       raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
     select string_agg(piece,'' order by idx) into candidate from (
       select -1 idx,split_part(header_text,probe_text,1)||'[' piece
       union all
       select frame_index,case when frame_index=0 then frame_json::text else ', '||frame_json::text end
         from public.race_safe_checkpoint_frames_v1 where stage_id=p_stage_id and frame_index>=0 and frame_index<sh.frame_count
       union all
       select sh.frame_count,']'||split_part(header_text,probe_text,2)
     ) assembled;
     if octet_length(candidate)<>page_bytes+octet_length(header_text)-octet_length(probe_text)
       then raise exception 'Checkpoint byte count mismatch';end if;

     update public.race_safe_checkpoint_shards_v1 set checkpoint_bytes=octet_length(candidate) where stage_id=p_stage_id;
   end if;
   result:=public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,10,candidate,'safe_mode_step_9_complete');
   if paged then delete from ppm_race_norm_internal.ppm_race_normalize_progress_v1 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;end if;
 elsif result is null then raise exception 'Invalid recovery action';end if;
 if result->>'status' is distinct from 'saved' then raise exception 'Recovery save rejected';end if;
 insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
 values(p_stage_id,x.race_id,p_simulation_run_id,'auto_checkpoint_recovery',p_action,result);
 if p_action<>'incidents' then perform public.universal_race_stage_kick_safe_worker_v1();end if;
 return result;
end $function$;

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
  initial_corrected_incidents boolean := false;
  initial_paged_normalization boolean := false;
  step9_meta jsonb;
  enrich_meta jsonb;
  route_meta jsonb;
  enrich_pages boolean:=false;
  enrich_candidate boolean:=false;
  step9_paged_compatible boolean := false;
begin
  IF NOT ppm_global_background_private.critical_enter() THEN
    RETURN jsonb_build_object('status','idle','reason','global_background_lane_busy');
  END IF;
  IF EXISTS(SELECT 1 FROM public.race_stage_simulation_runs r
    WHERE r.status='running' AND r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
      AND r.result_summary_json->>'survival_phase' IN ('pass1_resume_claimed','pass1_payload_loading','pass1_started','pass2_resume_claimed','pass2_payload_loading','pass2_started','pass2_engine_started')
      AND coalesce(nullif(r.result_summary_json->>'survival_heartbeat_at_real','')::timestamptz,r.updated_at,r.started_at,r.created_at)>clock_timestamp()-interval '5 minutes'
      AND NOT EXISTS(SELECT 1 FROM public.race_stage_safe_calculation_v1 x WHERE x.stage_id=r.stage_id AND x.simulation_run_id=r.id AND x.status IN ('pending','running','completed')))
  THEN RETURN jsonb_build_object('status','idle','reason','legacy_race_owner_busy');END IF;
  -- Serialize claim decisions, not simulation work. Busy callers return idle
  -- without allocating a lease, altering a checkpoint or consuming a retry.
  if not pg_try_advisory_xact_lock(hashtextextended('ppm_heavy_race_claim_gate_v1',0)) then
    return jsonb_build_object('status','idle','reason','claim_gate_busy');
  end if;
  -- A failed shard preparation used to leave large checkpoints unclaimable.
  select s.* into v_row from public.race_stage_safe_calculation_v1 s
   where s.step in (9,10) and s.status='pending' and s.lease_token is null
     and not exists (
      select 1 from public.race_stage_safe_calculation_v1 active
      where active.status='running' and active.step>=7
        and active.lease_token is not null and active.lease_expires_at>=clock_timestamp()
    )
     and s.updated_at<clock_timestamp()-interval '25 seconds'
     and s.checkpoint_json->>'step9PageProtocolV1' is distinct from 'true'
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
    -- Finish the repair transaction before loading another heavy payload.
    return jsonb_build_object('status','idle','reason','shard_repair_attempted');
  end if;
  select *
    into v_row
  from public.race_stage_safe_calculation_v1 s
  where s.status in ('pending','running')
    and not (s.status='pending' and s.step>=8 and s.updated_at>clock_timestamp()-interval '5 seconds')
    and (s.step<7 or not exists (
      select 1 from public.race_stage_safe_calculation_v1 active
      where active.status='running' and active.step>=7
        and active.lease_token is not null and active.lease_expires_at>=clock_timestamp()
    ))
    -- Do not consume a retry for an invalid parent run or stale owner.
    and not exists (select from public.race_stage_calculation_quarantine_v1 q where q.stage_id=s.stage_id)
    and exists (
      select 1 from public.race_stage_simulation_runs r
      join public.race_stage_automation_state a on a.stage_id=r.stage_id and a.simulation_run_id=r.id
      where r.id=s.simulation_run_id and r.stage_id=s.stage_id
        and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
    )
    and (s.lease_expires_at is null or s.lease_expires_at < clock_timestamp())
    and (
      s.step < 9
      or (octet_length(s.checkpoint_text) < 12000000 and s.checkpoint_json->>'step9PageProtocolV1' is distinct from 'true')
      or exists (
        select 1 from public.race_safe_checkpoint_shards_v1 shards
        where shards.stage_id=s.stage_id
          and shards.simulation_run_id=s.simulation_run_id
      )
    )
    and not exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=s.stage_id
    )
  order by case when s.step>=7 then 0 else 1 end,s.created_at,s.updated_at asc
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

  if v_row.step=8 then
    enrich_candidate:=coalesce(v_row.checkpoint_json->>'enrichPages'='true',false) or exists(
      select from public.race_stage_simulation_runs r where r.id=v_row.simulation_run_id and r.stage_id=v_row.stage_id
      and r.result_summary_json->>'survival_phase'='safe_mode_step_8_incidents_complete');
  end if;
  -- Only use the small routing and phase records before the heartbeat replaces the phase.
  -- Resumed rider and team batches must not reparse the full checkpoint here.
  if v_row.step=8 and v_row.step_attempt_count=0 then
    select exists (
      select from private.version_i_stage pin
      join public.race_stage_simulation_runs run on run.stage_id=pin.stage_id
      where pin.stage_id=v_row.stage_id and run.id=v_row.simulation_run_id
        and pin.revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
        and run.result_summary_json->>'survival_phase'='safe_mode_step_7_complete'
    ) into initial_corrected_incidents;
  end if;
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

  -- For already-prepared step 9, route the first attempt through the same
  -- lease-bound recovery worker. Read only bounded metadata, not checkpoint_text.
  if v_row.step=9 then
    select h.checkpoint_meta into step9_meta
      from public.race_safe_checkpoint_shards_v1 h
      where h.stage_id=v_row.stage_id and h.simulation_run_id=v_row.simulation_run_id;
    step9_paged_compatible:=step9_meta is not null
      and not (step9_meta ?| array['step9ReplayCursor','baseReplayTimeline','baseFinishResolution',
       'provisionalIntermediatePointBattles','provisionalIntermediatePointFinalization',
       'phase1RoadRaceResolution','phase2RoadRaceResolution','phase3RoadRaceResolution'])
      and coalesce(step9_meta#>'{replayTimeline,checkpoints}'='[]'::jsonb,false);
    initial_paged_normalization:=v_row.step_attempt_count=0 and step9_paged_compatible
      and coalesce(((step9_meta->>'selectedEngineLaneV1'='baseline_universal'
         and step9_meta->>'selectedEngineSourceCommit'='10aa4634882d0c8619a65c03595b960bde1c3996')
        or (step9_meta->>'selectedEngineLaneV1'='v1_terrain_i'
         and step9_meta->>'selectedEngineSourceCommit' in ('3668d217266411773650bb36b0411d6e082e0520','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f')
         and step9_meta->>'terrainPilotRunId'=v_row.simulation_run_id::text)),false);
  end if;
  -- Keep the common resume path free of checkpoint parsing. A retry or
  -- a fresh dispatch needs only the routing fields. Existing progress wins.
  if v_row.step=8 and enrich_candidate and not initial_corrected_incidents
     and not (v_row.checkpoint_json ?| array['incidentCursor','enrichDisabled']) then
    select checkpoint_meta into enrich_meta from ppm_race_enrich_internal.progress
      where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
  end if;
  if v_row.step=8 and ((enrich_candidate and enrich_meta is null and not initial_corrected_incidents
       and not (v_row.checkpoint_json ?| array['incidentCursor','enrichDisabled']))
       or v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor' or initial_corrected_incidents) then
    select to_jsonb(d) into route_meta from json_to_record(v_row.checkpoint_text::json) as d(
      "step8Substage" jsonb, "step8FrameCursor" jsonb, "selectedEngineLaneV1" jsonb,
      "selectedEngineSourceCommit" jsonb,"terrainPilotRunId" jsonb);
  end if;
  -- Initial corrected step8 rider/team enrichment uses the existing recovery
  -- lease. Already staged resumes inspect only small metadata.
  if v_row.step=8 and enrich_candidate and not initial_corrected_incidents and not (v_row.checkpoint_json ?| array['incidentCursor','enrichDisabled']) then
    if enrich_meta is null then enrich_meta:=route_meta;end if;
    enrich_pages:=coalesce(enrich_meta->>'step8Substage' in ('riders','teams')
      and coalesce((enrich_meta->>'step8FrameCursor')::int,0)=0
      and enrich_meta->>'selectedEngineLaneV1'='v1_terrain_i'
      and enrich_meta->>'selectedEngineSourceCommit'='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
      and enrich_meta->>'terrainPilotRunId'=v_row.simulation_run_id::text,false);
  end if;
  -- Resume only a pinned, supported calculation. Keep primary processing and retry ceilings.
  if (enrich_pages or (v_row.step=8 and (v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor' or initial_corrected_incidents)
       and coalesce(route_meta->>'step8Substage','incidents')='incidents')
      or (v_row.step=9 and (v_row.step_attempt_count>=1 or initial_paged_normalization) and step9_paged_compatible and exists(
         select from public.race_safe_checkpoint_shards_v1 sh where sh.stage_id=v_row.stage_id and sh.simulation_run_id=v_row.simulation_run_id)))
     and exists(select from public.race_stage_simulation_runs r where r.id=v_row.simulation_run_id and r.status='running'
       and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1')
     and not exists(select from public.race_stage_calculation_quarantine_v1 where stage_id=v_row.stage_id)
  then
    declare
      source jsonb:=case when v_row.step=9 then step9_meta when enrich_pages then enrich_meta else route_meta end;
      request_id bigint;
    begin
      if initial_corrected_incidents and (
        source->>'selectedEngineLaneV1' is distinct from 'v1_terrain_i'
        or source->>'selectedEngineSourceCommit' is distinct from 'fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
        or source->>'terrainPilotRunId' is distinct from v_row.simulation_run_id::text
      ) then raise exception 'Unexpected initial incident checkpoint'; end if;
      if (source->>'selectedEngineLaneV1'='baseline_universal' and source->>'selectedEngineSourceCommit'='10aa4634882d0c8619a65c03595b960bde1c3996')
        or (source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit' in ('3668d217266411773650bb36b0411d6e082e0520','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'))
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
          set checkpoint_json=coalesce(checkpoint_json,'{}'::jsonb)||jsonb_build_object('recoveryLease',v_token)||case when enrich_pages then '{"enrichPages":true}'::jsonb else '{}'::jsonb end
          where stage_id=v_row.stage_id and lease_token=v_token;
        insert into public.race_engine_calculation_survival_audit_v1(stage_id,race_id,simulation_run_id,action,reason,details)
        values(v_row.stage_id,v_row.race_id,v_row.simulation_run_id,'dispatch_checkpoint_recovery',
          case when initial_corrected_incidents or initial_paged_normalization then 'bounded_first_attempt' else 'bounded_retry' end,jsonb_build_object('request',request_id,'step',v_row.step,'attempt',v_row.step_attempt_count+1));
        return jsonb_build_object('status','recovery_dispatched','step',v_row.step);
      end if;
    exception when others then
      raise warning 'Recovery dispatch failed for stage %, SQLSTATE %',v_row.stage_id,sqlstate;
      if enrich_pages or initial_paged_normalization or
         (v_row.step=9 and step9_paged_compatible) then
        update public.race_stage_safe_calculation_v1
          set status='pending',lease_token=null,lease_expires_at=null,
              checkpoint_json=(coalesce(checkpoint_json,'{}'::jsonb)-'recoveryLease')||case when enrich_pages then '{"enrichPages":true}'::jsonb else '{}'::jsonb end,
              updated_at=clock_timestamp(),last_error='Recovery dispatch failed; retry after next scheduled claim.'
          where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id and lease_token=v_token;
        return jsonb_build_object('status','idle','reason','paged_recovery_dispatch_failed');
      end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_finalize_checkpoint_chunks_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_chunk_count integer, p_next_step integer, p_phase text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET lock_timeout TO '2s'
AS $function$
declare v_text text;v_count integer;v_min integer;v_max integer;v_result jsonb;v_bytes bigint;
begin
  PERFORM pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));

 if p_chunk_count is null or p_chunk_count<1 or p_chunk_count>201 then raise exception 'Invalid chunk count'; end if;
 -- Use the same lease row lock order as the chunk uploader and final submission.
 -- A replaced token cannot cause a large text allocation or consume a retry.
 perform 1 from public.race_stage_safe_calculation_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token and status='running'
   and lease_expires_at>clock_timestamp()
   and checkpoint_json->>'step9PageProtocolV1' is distinct from 'true'
 for update;
 if not found then return jsonb_build_object('status','stale_lease'); end if;
 -- Validate the manifest before assembling the checkpoint. Incomplete transfers
 -- must not allocate the whole partial payload or write a new checkpoint.
 select count(*),min(chunk_index),max(chunk_index),sum(octet_length(chunk_text))
 into v_count,v_min,v_max,v_bytes
 from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 if v_count<>p_chunk_count or v_min<>0 or v_max<>p_chunk_count-1 then
  raise exception 'Incomplete checkpoint transfer % of %',v_count,p_chunk_count;
 end if;
 -- Bound memory before assembly. Preserve the prior checkpoint and chunks on rejection.
 if v_bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
 select string_agg(chunk_text,'' order by chunk_index)
 into v_text from public.race_safe_checkpoint_transfer_chunks_v1
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 v_result:=public.universal_race_stage_save_safe_step_v2(p_stage_id,p_simulation_run_id,p_lease_token,p_next_step,v_text,p_phase);
 if v_result->>'status'='saved' then
  -- A new legacy text upload supersedes the previous replay. Recovery
  -- commits that already updated their own pages use the direct save path.
  if p_next_step in (9,10) then
    delete from public.race_safe_checkpoint_shards_v1 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id;
  end if;
  delete from public.race_safe_checkpoint_transfer_chunks_v1
  where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id and lease_token=p_lease_token;
 end if;
 return v_result;
end $function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_prepare_checkpoint_shards_v1(p_stage_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','pg_temp' SET statement_timeout TO '120s'
SET lock_timeout TO '2s' SET work_mem TO '2MB'
AS $function$
declare
  s public.race_stage_safe_calculation_v1%rowtype;
  n integer; bytes integer; meta jsonb; timeline json; frames json; tmeta jsonb;
  probe_text text; header_text text; duplicate_branch boolean; full_doc jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));
  select * into s from public.race_stage_safe_calculation_v1
    where stage_id=p_stage_id and step in (9,10) and status in ('running','pending','failed') for update;
  if not found then return jsonb_build_object('status','not_eligible'); end if;
  if exists(select from public.race_stage_authoritative_runs a where a.stage_id=p_stage_id)
    then return jsonb_build_object('status','already_published'); end if;
  if s.checkpoint_json->>'step9PageProtocolV1'='true' then
    raise exception 'Step9 paged checkpoint refuses stale shard reconstruction';
  end if;
  bytes:=octet_length(s.checkpoint_text);
  if bytes>100663296 then raise exception using errcode='54000',message='PPM_CHECKPOINT_OVER_96_MIB';end if;
  -- Extract the exact array using the native JSON parser. Reparse only the
  -- reduced header. The fast path must remove exactly one literal match.
  frames:=s.checkpoint_text::json #> '{replayTimeline,checkpoints}';
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint';end if;
  if octet_length(frames::text)>65536 then
    probe_text:=to_jsonb(gen_random_uuid()::text)::text;
    header_text:=replace(s.checkpoint_text collate "C",frames::text,probe_text);
    if octet_length(header_text)=bytes-octet_length(frames::text)+octet_length(probe_text)
       and octet_length(header_text)<=12582912 then
      meta:=header_text::jsonb;
      if meta #> '{replayTimeline,checkpoints}' = probe_text::jsonb then
        meta:=jsonb_set(meta,'{replayTimeline,checkpoints}','[]');
      else meta:=null;end if;
    end if;
    header_text:=null;
  end if;
  if meta is null then
  -- Limit a fallback to small inputs or to the previous unambiguous,
  -- structurally parsed path. Never join a complete large JSONB replay.
  frames:=null;
  select count(*) filter(where k='replayTimeline')>1,
      (array_agg(v) filter(where k='replayTimeline'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'replayTimeline'),'{}'::jsonb)
    into duplicate_branch,timeline,meta
    from json_each(s.checkpoint_text::json) with ordinality as j(k,v,ord);
  if not duplicate_branch then
    select count(*) filter(where k='checkpoints')>1,
      (array_agg(v) filter(where k='checkpoints'))[1],
      coalesce(jsonb_object_agg(k,v::jsonb order by ord) filter(where k<>'checkpoints'),'{}'::jsonb)
      into duplicate_branch,frames,tmeta
      from json_each(timeline) with ordinality as j(k,v,ord);
    timeline:=null;
  end if;
  if duplicate_branch then
    if bytes>2097152 then raise exception using errcode='22023',message='PPM_NONCANONICAL_CHECKPOINT_REQUIRES_REVIEW'; end if;
    full_doc:=s.checkpoint_text::jsonb;
    meta:=jsonb_set(full_doc,'{replayTimeline,checkpoints}','[]');
    frames:=(full_doc#>'{replayTimeline,checkpoints}')::json;
  else
    meta:=meta||jsonb_build_object('replayTimeline',tmeta||'{"checkpoints":[]}'::jsonb);
  end if;
  if json_typeof(frames) is distinct from 'array' then raise exception 'No valid replay frames in checkpoint'; end if;
  end if;
  delete from public.race_safe_checkpoint_shards_v1 where stage_id=p_stage_id;
  insert into public.race_safe_checkpoint_shards_v1(stage_id,simulation_run_id,checkpoint_meta,frame_count,checkpoint_bytes)
    values(p_stage_id,s.simulation_run_id,meta,0,bytes);
  insert into public.race_safe_checkpoint_frames_v1(stage_id,frame_index,frame_json)
    select p_stage_id,(ord-1)::integer,v::jsonb
    from json_array_elements(frames) with ordinality j(v,ord);
  get diagnostics n=row_count;
  update public.race_safe_checkpoint_shards_v1 set frame_count=n where stage_id=p_stage_id;
  return jsonb_build_object('status','prepared','stage_id',p_stage_id,'frames',n,'checkpoint_bytes',bytes);
end $function$;

CREATE OR REPLACE FUNCTION public.universal_race_stage_save_safe_step_v2(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_next_step integer, p_checkpoint_text text, p_phase text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '60s'
 SET lock_timeout TO '2s'
AS $function$
declare
  v_updated integer := 0;
begin
  PERFORM pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));

  if p_checkpoint_text is null or octet_length(p_checkpoint_text)=0 then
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
     and status='running'
     and lease_expires_at>clock_timestamp()
     and checkpoint_json->>'step9PageProtocolV1' is distinct from 'true';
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

CREATE OR REPLACE FUNCTION public.universal_race_stage_write_checkpoint_chunk_v1(p_stage_id uuid, p_simulation_run_id uuid, p_lease_token uuid, p_chunk_index integer, p_chunk_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET lock_timeout TO '2s'
AS $function$
begin
  PERFORM pg_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0));

 if p_chunk_index is null or p_chunk_index < 0 or p_chunk_index > 200 or p_chunk_text is null or octet_length(p_chunk_text)>4000000 then
  raise exception 'Invalid checkpoint chunk';
 end if;
 update public.race_stage_safe_calculation_v1
 set lease_expires_at=clock_timestamp()+interval '90 seconds'
 where stage_id=p_stage_id and simulation_run_id=p_simulation_run_id
 and lease_token=p_lease_token and status='running' and lease_expires_at>clock_timestamp();
 if not found then return jsonb_build_object('status','stale_lease'); end if;
 insert into public.race_safe_checkpoint_transfer_chunks_v1(stage_id,simulation_run_id,lease_token,chunk_index,chunk_text)
 values(p_stage_id,p_simulation_run_id,p_lease_token,p_chunk_index,p_chunk_text)
 on conflict(stage_id,simulation_run_id,lease_token,chunk_index)
 do update set chunk_text=excluded.chunk_text;
 return jsonb_build_object('status','saved_chunk','chunk_index',p_chunk_index);
end $function$;
