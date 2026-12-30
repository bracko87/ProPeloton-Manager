-- Standalone REVIEW candidate. Never apply to production until all workload adapters are fenced.
BEGIN;
CREATE SCHEMA ppm_workload_review;
REVOKE ALL ON SCHEMA ppm_workload_review FROM PUBLIC;
CREATE ROLE ppm_review_worker NOLOGIN;
CREATE ROLE ppm_review_coordinator NOLOGIN;
CREATE ROLE ppm_review_supervisor NOLOGIN;
CREATE TABLE ppm_workload_review.jobs (
 id text PRIMARY KEY CHECK(length(id) BETWEEN 1 AND 200),
 priority integer NOT NULL CHECK(priority BETWEEN 0 AND 5),
 deadline timestamptz NOT NULL,
 status text NOT NULL DEFAULT 'queued' CHECK(status IN ('queued','running','done','quarantined')),
 ready_at timestamptz NOT NULL DEFAULT '-infinity',
 failures integer NOT NULL DEFAULT 0 CHECK(failures BETWEEN 0 AND 3),
 checkpoint bigint NOT NULL DEFAULT 0 CHECK(checkpoint>=0),
 payload bytea NOT NULL DEFAULT ''::bytea CHECK(octet_length(payload)<=262144),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX ON ppm_workload_review.jobs(deadline,priority,created_at,id) WHERE status='queued';
CREATE UNIQUE INDEX one_running ON ppm_workload_review.jobs((status)) WHERE status='running';
CREATE TABLE ppm_workload_review.gate (
 id boolean PRIMARY KEY CHECK(id), owner text REFERENCES ppm_workload_review.jobs(id),
 epoch bigint NOT NULL DEFAULT 0, token uuid, expires timestamptz,
 next_at timestamptz NOT NULL DEFAULT '-infinity',
 released_xid xid8, pending_buffer integer NOT NULL DEFAULT 0 CHECK(pending_buffer IN(0,60,120)),
 CHECK((owner IS NULL AND token IS NULL AND expires IS NULL) OR
       (owner IS NOT NULL AND token IS NOT NULL AND expires IS NOT NULL AND pending_buffer=0))
);
INSERT INTO ppm_workload_review.gate(id) VALUES(true);
CREATE TABLE ppm_workload_review.recovery_audit(
 epoch bigint PRIMARY KEY, job_id text NOT NULL, evidence text NOT NULL,
 recovered_at timestamptz NOT NULL DEFAULT clock_timestamp(), supervisor text NOT NULL
);
ALTER TABLE ppm_workload_review.jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE ppm_workload_review.gate ENABLE ROW LEVEL SECURITY;
ALTER TABLE ppm_workload_review.recovery_audit ENABLE ROW LEVEL SECURITY;

CREATE FUNCTION ppm_workload_review.enqueue(p_id text,p_priority integer,p_deadline timestamptz)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
BEGIN
 INSERT INTO jobs(id,priority,deadline) VALUES(p_id,p_priority,p_deadline) ON CONFLICT(id) DO NOTHING;
 RETURN FOUND;
END $$;

CREATE FUNCTION ppm_workload_review.claim()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE g gate%ROWTYPE; j jobs%ROWTYPE; t timestamptz;
BEGIN
 SELECT * INTO STRICT g FROM gate WHERE id FOR UPDATE NOWAIT;
 t:=clock_timestamp();
 IF g.owner IS NOT NULL THEN RETURN NULL; END IF;
 -- Begin cooldown only on a separate committed observation of release.
 IF g.pending_buffer>0 THEN
  IF g.released_xid IS NOT DISTINCT FROM pg_current_xact_id_if_assigned() THEN RETURN NULL; END IF;
  UPDATE gate SET next_at=t+make_interval(secs=>g.pending_buffer),pending_buffer=0,released_xid=NULL WHERE id;
  RETURN NULL;
 END IF;
 IF t<g.next_at THEN RETURN NULL; END IF;
 SELECT * INTO j FROM jobs WHERE status='queued' AND ready_at<=t
 ORDER BY least(deadline,created_at+interval '30 minutes'),priority,created_at,id
 LIMIT 1 FOR UPDATE NOWAIT;
 IF NOT FOUND THEN RETURN NULL; END IF;
 UPDATE jobs SET status='running' WHERE id=j.id;
 UPDATE gate SET owner=j.id,epoch=epoch+1,token=gen_random_uuid(),expires=t+interval '90 seconds'
 WHERE id RETURNING * INTO g;
 RETURN jsonb_build_object('id',j.id,'epoch',g.epoch,'token',g.token,'checkpoint',j.checkpoint,
 'payload',encode(j.payload,'base64'),'expires',g.expires);
EXCEPTION WHEN lock_not_available THEN RETURN NULL;
END $$;

-- Fence every adapter's mutation in the SAME transaction as its writes.
CREATE FUNCTION ppm_workload_review.assert_fence(p_id text,p_epoch bigint,p_token uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE g gate%ROWTYPE;
BEGIN
 SELECT * INTO STRICT g FROM gate WHERE id FOR UPDATE NOWAIT;
 IF p_id IS NULL OR p_epoch IS NULL OR p_token IS NULL OR
 g.owner IS DISTINCT FROM p_id OR g.epoch IS DISTINCT FROM p_epoch OR g.token IS DISTINCT FROM p_token
 OR g.expires IS NULL OR g.expires<=clock_timestamp() THEN
  RAISE EXCEPTION 'Stale or invalid workload owner' USING ERRCODE='55000';
 END IF;
END $$;

CREATE FUNCTION ppm_workload_review.heartbeat(p_id text,p_epoch bigint,p_token uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 UPDATE gate SET expires=clock_timestamp()+interval '90 seconds' WHERE id;
 RETURN true;
EXCEPTION WHEN object_not_in_prerequisite_state OR lock_not_available THEN RETURN false;
END $$;

CREATE FUNCTION ppm_workload_review.finish(p_id text,p_epoch bigint,p_token uuid,p_outcome text,p_position bigint DEFAULT NULL,p_payload bytea DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE j jobs%ROWTYPE; t timestamptz;
BEGIN
 PERFORM assert_fence(p_id,p_epoch,p_token);
 IF p_outcome IS NULL OR p_outcome NOT IN('done','yield','failed') THEN RAISE EXCEPTION 'Invalid outcome'; END IF;
 SELECT * INTO STRICT j FROM jobs WHERE id=p_id FOR UPDATE NOWAIT;
 t:=clock_timestamp();
 IF p_outcome='failed' THEN
  UPDATE jobs SET failures=failures+1,status=CASE WHEN failures+1>=3 THEN 'quarantined' ELSE 'queued' END,
   ready_at=t+make_interval(secs=>120*(1<<least(failures,2))) WHERE id=p_id;
 ELSE
  IF p_position IS NULL OR p_position<j.checkpoint OR p_payload IS NULL OR octet_length(p_payload)>262144
   OR (p_outcome='yield' AND p_position=j.checkpoint) THEN RAISE EXCEPTION 'Invalid checkpoint'; END IF;
  UPDATE jobs SET checkpoint=p_position,payload=p_payload,failures=0,status=CASE WHEN p_outcome='done' THEN 'done' ELSE 'queued' END
   WHERE id=p_id;
 END IF;
 UPDATE gate SET owner=NULL,token=NULL,expires=NULL,released_xid=pg_current_xact_id(),pending_buffer=CASE WHEN p_outcome='failed' THEN 120 ELSE 60 END WHERE id;
 RETURN true;
EXCEPTION WHEN object_not_in_prerequisite_state OR lock_not_available THEN RETURN false;
END $$;

-- Separate authority. An expired lease alone is NOT termination evidence.
-- Supervisor must independently prove termination before calling this routine;
-- evidence is an audit reference, not an automatic attestation.
CREATE FUNCTION ppm_workload_review.recover_expired(p_epoch bigint,p_evidence text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ppm_workload_review,pg_temp AS $$
DECLARE g gate%ROWTYPE; t timestamptz;
BEGIN
 SELECT * INTO STRICT g FROM gate WHERE id FOR UPDATE NOWAIT;
 t:=clock_timestamp();
 IF p_epoch IS NULL OR g.owner IS NULL OR g.epoch<>p_epoch OR g.expires>t
 OR p_evidence IS NULL OR length(btrim(p_evidence)) NOT BETWEEN 12 AND 1000 THEN RETURN false; END IF;
 INSERT INTO recovery_audit(epoch,job_id,evidence,supervisor) VALUES(g.epoch,g.owner,p_evidence,session_user);
 UPDATE jobs SET failures=failures+1,status=CASE WHEN failures+1>=3 THEN 'quarantined' ELSE 'queued' END,
  ready_at=t+make_interval(secs=>120*(1<<least(failures,2))) WHERE id=g.owner;
 UPDATE gate SET owner=NULL,token=NULL,expires=NULL,released_xid=pg_current_xact_id(),pending_buffer=120 WHERE id;
 RETURN true;
EXCEPTION WHEN lock_not_available THEN RETURN false;
END $$;
REVOKE ALL ON ALL TABLES IN SCHEMA ppm_workload_review FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA ppm_workload_review FROM PUBLIC;
GRANT USAGE ON SCHEMA ppm_workload_review TO ppm_review_worker,ppm_review_coordinator,ppm_review_supervisor;
GRANT EXECUTE ON FUNCTION ppm_workload_review.claim(),ppm_workload_review.assert_fence(text,bigint,uuid),
 ppm_workload_review.heartbeat(text,bigint,uuid),ppm_workload_review.finish(text,bigint,uuid,text,bigint,bytea) TO ppm_review_worker;
GRANT EXECUTE ON FUNCTION ppm_workload_review.enqueue(text,integer,timestamptz) TO ppm_review_coordinator;
GRANT EXECUTE ON FUNCTION ppm_workload_review.recover_expired(bigint,text) TO ppm_review_supervisor;
COMMIT;
