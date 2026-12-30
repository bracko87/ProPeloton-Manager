-- Private review only. Requires review/priority-zero-scheduler/install.sql.
-- No live table or job modification, no publication routines.
BEGIN;
CREATE TABLE ppm_workload_review.race_page_run (
 job_id text PRIMARY KEY REFERENCES ppm_workload_review.jobs(id),
 stage_id uuid NOT NULL, run_id uuid NOT NULL UNIQUE,
 revision text NOT NULL CHECK(revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'),
 first_pass int NOT NULL CHECK(first_pass BETWEEN 1 AND 4),
 pass_no int NOT NULL CHECK(pass_no BETWEEN 1 AND 5),
 state text NOT NULL CHECK(state IN ('ingest','transform','await_validation')),
 total int NOT NULL CHECK(total BETWEEN 1 AND 10000),
 ingested int NOT NULL DEFAULT 0 CHECK(ingested>=0),
 cursor int NOT NULL DEFAULT 0 CHECK(cursor>=0),
 output_cursor int NOT NULL DEFAULT 0 CHECK(output_cursor>=0),
 omitted int NOT NULL DEFAULT 0 CHECK(omitted>=0),
 metadata text NOT NULL CHECK(octet_length(metadata)<=2097152),
 UNIQUE(stage_id,run_id)
);
CREATE TABLE ppm_workload_review.race_frame (
 job_id text NOT NULL REFERENCES ppm_workload_review.race_page_run(job_id),
 pass_no int NOT NULL CHECK(pass_no BETWEEN 0 AND 4),
 ordinal int NOT NULL CHECK(ordinal>=0),
 frame_text text NOT NULL CHECK(octet_length(frame_text)<=2097152),
 PRIMARY KEY(job_id,pass_no,ordinal)
);
ALTER TABLE ppm_workload_review.race_page_run ENABLE ROW LEVEL SECURITY;
ALTER TABLE ppm_workload_review.race_frame ENABLE ROW LEVEL SECURITY;
-- The original JSON text is retained because JSONB key ordering affects existing
-- strict engine synchronization checks. Parse for validation, not storage.
CREATE FUNCTION ppm_workload_review.race_pages_begin(p_id text,p_epoch bigint,p_token uuid,p_stage uuid,p_run uuid,p_revision text,p_first_pass int,p_total int,p_metadata text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE m jsonb;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 IF p_metadata IS NULL OR octet_length(p_metadata)>2097152 THEN RAISE EXCEPTION 'Invalid metadata size'; END IF;
 m:=p_metadata::jsonb;
 IF jsonb_typeof(m)<>'object' OR jsonb_typeof(m->'replayTimeline') IS DISTINCT FROM 'object'
 OR (m->'replayTimeline') ? 'checkpoints' OR m ? 'baseReplayTimeline'
 OR jsonb_typeof(m->'calculationInput') IS DISTINCT FROM 'object'
 OR m#>>'{calculationInput,stage,stageId}' IS DISTINCT FROM p_stage::text
 OR m->>'terrainPilotRunId' IS DISTINCT FROM p_run::text
 OR m->>'selectedEngineSourceCommit' IS DISTINCT FROM p_revision
 THEN RAISE EXCEPTION 'Invalid or mismatched preserved metadata'; END IF;
 INSERT INTO race_page_run(job_id,stage_id,run_id,revision,first_pass,pass_no,state,total,metadata)
 VALUES(p_id,p_stage,p_run,p_revision,p_first_pass,p_first_pass,'ingest',p_total,p_metadata);
 RETURN true;
END $$;
CREATE FUNCTION ppm_workload_review.race_pages_head(p_id text,p_epoch bigint,p_token uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE r race_page_run%ROWTYPE;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 SELECT * INTO STRICT r FROM race_page_run WHERE job_id=p_id;
 RETURN jsonb_build_object('stageId',r.stage_id,'runId',r.run_id,'revision',r.revision,
 'phase',CASE r.pass_no WHEN 1 THEN 'riders' WHEN 2 THEN 'teams' WHEN 3 THEN 'points' WHEN 4 THEN 'normalize' ELSE 'validation' END,
 'state',r.state,'total',r.total,'ingested',r.ingested,'cursor',r.cursor,'outputCursor',r.output_cursor,'omitted',r.omitted,'metadata',r.metadata);
END $$;
-- Bounded writes: page size verified BEFORE storing. Compare ordinals using
-- exact JSON numbers, rejecting corrupt, non-object or duplicate source rows.
CREATE FUNCTION ppm_workload_review.race_pages_insert_frames(p_id text,p_pass int,p_start int,p_frames text[])
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE item text; idx int:=p_start; value jsonb;
BEGIN
 IF p_frames IS NULL OR cardinality(p_frames)>8 OR coalesce((SELECT sum(octet_length(x)) FROM unnest(p_frames) x),0)+cardinality(p_frames)+1>2097152 THEN
  RAISE EXCEPTION 'Invalid or oversized batch'; END IF;
 FOREACH item IN ARRAY p_frames LOOP
  IF item IS NULL THEN RAISE EXCEPTION 'Null frame'; END IF;
  value:=item::jsonb;
  IF jsonb_typeof(value) IS DISTINCT FROM 'object' OR value->'checkpointIndex' IS DISTINCT FROM to_jsonb(idx)
    OR jsonb_typeof(value->'riderStates') IS DISTINCT FROM 'array' OR jsonb_typeof(value->'checkpointId') IS DISTINCT FROM 'string' THEN
   RAISE EXCEPTION 'Invalid frame identity at %',idx; END IF;
  INSERT INTO race_frame VALUES(p_id,p_pass,idx,item);
  idx:=idx+1;
 END LOOP;
END $$;
-- Do not expose the unfenced internal insert helper to any worker role.
CREATE FUNCTION ppm_workload_review.race_pages_ingest(p_id text,p_epoch bigint,p_token uuid,p_start int,p_frames text[])
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE r race_page_run%ROWTYPE; n int;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 SELECT * INTO STRICT r FROM race_page_run WHERE job_id=p_id FOR UPDATE;
 n:=cardinality(p_frames);
 IF r.state<>'ingest' OR p_start IS DISTINCT FROM r.ingested OR n IS NULL OR n<1 OR p_start+n>r.total
 THEN RAISE EXCEPTION 'Invalid ingest cursor'; END IF;
 PERFORM race_pages_insert_frames(p_id,r.first_pass-1,p_start,p_frames);
 UPDATE race_page_run SET ingested=ingested+n,state=CASE WHEN ingested+n=total THEN 'transform' ELSE 'ingest' END WHERE job_id=p_id;
 IF NOT heartbeat(p_id,p_epoch,p_token) THEN RAISE EXCEPTION 'Expired lease'; END IF;
 RETURN p_start+n;
END $$;
CREATE FUNCTION ppm_workload_review.race_pages_read(p_id text,p_epoch bigint,p_token uuid,p_output boolean,p_ordinal int)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE r race_page_run%ROWTYPE; v text; p int;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 SELECT * INTO STRICT r FROM race_page_run WHERE job_id=p_id;
 IF p_ordinal IS NULL OR p_ordinal<0 OR p_output IS NULL OR r.state='ingest' THEN RAISE EXCEPTION 'Invalid page reader'; END IF;
 IF r.state='await_validation' THEN
  IF p_output OR p_ordinal>=r.total THEN RAISE EXCEPTION 'Invalid validation frame index'; END IF;
  p:=4;
 ELSE
  IF (p_output AND p_ordinal>=r.output_cursor) OR (NOT p_output AND p_ordinal>=r.total) THEN RAISE EXCEPTION 'Frame not committed'; END IF;
  p:=r.pass_no-CASE WHEN p_output THEN 0 ELSE 1 END;
 END IF;
 SELECT frame_text INTO STRICT v FROM race_frame WHERE job_id=p_id AND pass_no=p AND ordinal=p_ordinal;
 RETURN v;
END $$;
CREATE FUNCTION ppm_workload_review.race_pages_commit(p_id text,p_epoch bigint,p_token uuid,p_pass int,p_start int,p_output_start int,p_next int,p_frames text[],p_yield boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE r race_page_run%ROWTYPE; n int; consumed int; skip int; next_output int; seq bigint;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 SELECT * INTO STRICT r FROM race_page_run WHERE job_id=p_id FOR UPDATE;
 n:=cardinality(p_frames); consumed:=p_next-p_start; skip:=consumed-n;
 IF r.state<>'transform' OR p_pass IS DISTINCT FROM r.pass_no OR p_start IS DISTINCT FROM r.cursor
 OR p_output_start IS DISTINCT FROM r.output_cursor OR p_next IS NULL OR p_next>r.total
 OR consumed NOT BETWEEN 1 AND 16 OR n IS NULL OR n>8 OR p_yield IS NULL OR skip<0
 OR (r.pass_no<>3 AND skip<>0) OR (r.pass_no=3 AND (skip%2<>0 OR n+skip/2>8))
 THEN RAISE EXCEPTION 'Invalid or stale page cursor'; END IF;
 PERFORM race_pages_insert_frames(p_id,r.pass_no,r.output_cursor,p_frames);
 next_output:=r.output_cursor+n;
 IF p_next=r.total THEN
  IF next_output<1 THEN RAISE EXCEPTION 'Cannot produce an empty replay'; END IF;
  UPDATE race_page_run SET pass_no=pass_no+1,state=CASE WHEN pass_no=4 THEN 'await_validation' ELSE 'transform' END,
    total=next_output,cursor=0,output_cursor=0,omitted=omitted+skip WHERE job_id=p_id;
 ELSE
  UPDATE race_page_run SET cursor=p_next,output_cursor=next_output,omitted=omitted+skip WHERE job_id=p_id;
 END IF;
 -- The job operation counter is monotonic across passes. A normal page retains
 -- the single global heavy lease; a requested bounded time slice releases it
 -- through the scheduler's committed 60-second cooldown.
 SELECT checkpoint+1 INTO STRICT seq FROM jobs WHERE id=p_id FOR UPDATE;
 IF p_yield THEN
  IF NOT finish(p_id,p_epoch,p_token,'yield',seq,''::bytea) THEN RAISE EXCEPTION 'Gate rejected yield'; END IF;
 ELSE
  UPDATE jobs SET checkpoint=seq WHERE id=p_id;
  IF NOT heartbeat(p_id,p_epoch,p_token) THEN RAISE EXCEPTION 'Expired lease'; END IF;
 END IF;
 RETURN jsonb_build_object('cursor',p_next,'outputCursor',next_output,'state',CASE WHEN p_next=r.total THEN 'pass_complete' ELSE 'committed' END);
END $$;
REVOKE ALL ON TABLE ppm_workload_review.race_page_run,ppm_workload_review.race_frame FROM PUBLIC;
REVOKE ALL ON FUNCTION ppm_workload_review.race_pages_begin(text,bigint,uuid,uuid,uuid,text,int,int,text),
 ppm_workload_review.race_pages_head(text,bigint,uuid),
 ppm_workload_review.race_pages_insert_frames(text,int,int,text[]),
 ppm_workload_review.race_pages_ingest(text,bigint,uuid,int,text[]),
 ppm_workload_review.race_pages_read(text,bigint,uuid,boolean,int),
 ppm_workload_review.race_pages_commit(text,bigint,uuid,int,int,int,int,text[],boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION ppm_workload_review.race_pages_begin(text,bigint,uuid,uuid,uuid,text,int,int,text),
 ppm_workload_review.race_pages_head(text,bigint,uuid),ppm_workload_review.race_pages_ingest(text,bigint,uuid,int,text[]),
 ppm_workload_review.race_pages_read(text,bigint,uuid,boolean,int),ppm_workload_review.race_pages_commit(text,bigint,uuid,int,int,int,int,text[],boolean)
 TO ppm_review_worker;
COMMIT;
