-- Synthetic adapter contract; never install on a live game.
BEGIN;
CREATE TABLE ppm_workload_review.fixture_clock(id boolean PRIMARY KEY, game_tick int NOT NULL);
INSERT INTO ppm_workload_review.fixture_clock VALUES(true,0);
CREATE TABLE ppm_workload_review.fixture_frames(n int PRIMARY KEY, value int NOT NULL);
CREATE TABLE ppm_workload_review.fixture_riders(id int PRIMARY KEY, skill int NOT NULL);
INSERT INTO ppm_workload_review.fixture_riders SELECT i,100 FROM generate_series(1,600)i;
-- Lightweight clock transaction enqueues a stable work key without running development.
CREATE FUNCTION ppm_workload_review.fixture_tick() RETURNS void LANGUAGE plpgsql AS $$
DECLARE t int;
BEGIN
 UPDATE ppm_workload_review.fixture_clock SET game_tick=game_tick+1 WHERE id RETURNING game_tick INTO t;
 IF t=50 THEN PERFORM ppm_workload_review.enqueue('development:50',1,now()); END IF;
END $$;
-- Bounded, deterministic race fixture: fence and persist the cursor with the actual writes.
CREATE FUNCTION ppm_workload_review.fixture_batch(p_id text,p_epoch bigint,p_token uuid,p_limit int)
RETURNS boolean LANGUAGE plpgsql AS $$
DECLARE pos int; last_pos int; result text;
BEGIN
 IF p_limit NOT BETWEEN 1 AND 25 OR p_limit IS NULL THEN RAISE EXCEPTION 'batch size'; END IF;
 PERFORM ppm_workload_review.assert_fence(p_id,p_epoch,p_token);
 SELECT checkpoint INTO STRICT pos FROM ppm_workload_review.jobs WHERE id=p_id;
 IF p_id='race:fixture' THEN
  last_pos:=least(pos+p_limit,250);
  INSERT INTO ppm_workload_review.fixture_frames SELECT i,(i*37+11)%997 FROM generate_series(pos+1,last_pos)i;
  result:=CASE WHEN last_pos=250 THEN 'done' ELSE 'yield' END;
 ELSIF p_id='development:50' THEN
  last_pos:=least(pos+p_limit,600);
  UPDATE ppm_workload_review.fixture_riders SET skill=skill+1 WHERE id>pos AND id<=last_pos;
  result:=CASE WHEN last_pos=600 THEN 'done' ELSE 'yield' END;
 ELSE RAISE EXCEPTION 'unknown fixture';
 END IF;
 IF NOT ppm_workload_review.finish(p_id,p_epoch,p_token,result,last_pos,''::bytea) THEN RAISE EXCEPTION 'atomic finish failed'; END IF;
 RETURN true;
END $$;
DO $$
DECLARE a jsonb; old_a jsonb; i int;
BEGIN
 FOR i IN 1..100 LOOP PERFORM ppm_workload_review.fixture_tick(); END LOOP;
 IF (SELECT game_tick FROM ppm_workload_review.fixture_clock)<>100 OR
 (SELECT count(*) FROM ppm_workload_review.jobs WHERE id='development:50')<>1 OR
 EXISTS(SELECT FROM ppm_workload_review.fixture_riders WHERE skill<>100)
 THEN RAISE EXCEPTION 'clock isolation'; END IF;
 PERFORM ppm_workload_review.enqueue('race:fixture',0,now()-interval '1 minute');
 FOR i IN 1..34 LOOP
  -- Fixture-only elapsed time simulation; production worker may never modify gate.
  UPDATE ppm_workload_review.gate SET next_at='-infinity',pending_buffer=0,released_xid=NULL;
  a:=ppm_workload_review.claim();
  IF a IS NULL THEN RAISE EXCEPTION 'missing batch %',i; END IF;
  IF i=2 THEN
   BEGIN
    PERFORM ppm_workload_review.fixture_batch(old_a->>'id',(old_a->>'epoch')::bigint,(old_a->>'token')::uuid,25);
    RAISE EXCEPTION 'stale batch accepted';
   EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
   END;
  END IF;
  PERFORM ppm_workload_review.fixture_batch(a->>'id',(a->>'epoch')::bigint,(a->>'token')::uuid,25);
  old_a:=a;
 END LOOP;
 IF (SELECT count(*) FROM ppm_workload_review.fixture_frames)<>250 OR
 EXISTS(SELECT FROM ppm_workload_review.fixture_frames WHERE value<>(n*37+11)%997) OR
 EXISTS(SELECT FROM ppm_workload_review.fixture_riders WHERE skill<>101) OR
 EXISTS(SELECT FROM ppm_workload_review.jobs WHERE status<>'done') THEN RAISE EXCEPTION 'batch parity'; END IF;
 RAISE NOTICE 'PASS synthetic adapter contract: 100 clock ticks, 250 frames, 600 riders, 34 bounded batches, stale-write rejection, parity';
END $$;
ROLLBACK;
