-- Embedded or native PostgreSQL, disposable DB. Time adjustments only in fixture.
BEGIN;
DO $$
DECLARE a jsonb; b jsonb; e bigint; tok uuid; i integer;
BEGIN
 IF NOT ppm_workload_review.enqueue('a',1,now()) THEN RAISE EXCEPTION 'enqueue'; END IF;
 IF ppm_workload_review.enqueue('a',0,now()) THEN RAISE EXCEPTION 'duplicate'; END IF;
 PERFORM ppm_workload_review.enqueue('b',2,now()+interval '1 minute');
 a:=ppm_workload_review.claim(); e:=(a->>'epoch')::bigint; tok:=(a->>'token')::uuid;
 IF a->>'id' IS DISTINCT FROM 'a' THEN RAISE EXCEPTION 'priority'; END IF;
 FOR i IN 1..1000 LOOP
 IF ppm_workload_review.claim() IS NOT NULL THEN RAISE EXCEPTION 'overlap'; END IF;
 END LOOP;
 IF ppm_workload_review.heartbeat('a',NULL,tok) OR ppm_workload_review.heartbeat('a',e,NULL)
 OR ppm_workload_review.heartbeat('a',e,gen_random_uuid()) THEN RAISE EXCEPTION 'fence'; END IF;
 IF NOT ppm_workload_review.heartbeat('a',e,tok) THEN RAISE EXCEPTION 'heartbeat'; END IF;
 IF NOT ppm_workload_review.finish('a',e,tok,'yield',7,decode('010203','hex')) THEN RAISE EXCEPTION 'yield'; END IF;
 IF ppm_workload_review.claim() IS NOT NULL THEN RAISE EXCEPTION 'observe cooldown'; END IF;
 IF NOT (SELECT pending_buffer=60 FROM ppm_workload_review.gate) THEN RAISE EXCEPTION 'same transaction observed release'; END IF;
 -- Fixture simulates a different transaction; native suite exercises actual commit.
 UPDATE ppm_workload_review.gate SET released_xid='1'::xid8;
 PERFORM ppm_workload_review.claim();
 IF (SELECT next_at<clock_timestamp()+interval '59 seconds' FROM ppm_workload_review.gate) THEN RAISE EXCEPTION 'short buffer'; END IF;
 IF ppm_workload_review.claim() IS NOT NULL THEN RAISE EXCEPTION 'cooldown'; END IF;
 UPDATE ppm_workload_review.gate SET next_at=clock_timestamp()-interval '1 sec';
 b:=ppm_workload_review.claim();
 IF b->>'checkpoint' IS DISTINCT FROM '7' OR b->>'payload' IS DISTINCT FROM 'AQID' THEN RAISE EXCEPTION 'checkpoint'; END IF;
 IF ppm_workload_review.finish('a',e,tok,'done',8,''::bytea) THEN RAISE EXCEPTION 'stale owner'; END IF;
 e:=(b->>'epoch')::bigint; tok:=(b->>'token')::uuid;
 UPDATE ppm_workload_review.gate SET expires=clock_timestamp()-interval '1 second';
 IF ppm_workload_review.claim() IS NOT NULL OR ppm_workload_review.heartbeat('a',e,tok) THEN RAISE EXCEPTION 'expired'; END IF;
 IF ppm_workload_review.recover_expired(e,NULL) THEN RAISE EXCEPTION 'missing evidence'; END IF;
 IF NOT ppm_workload_review.recover_expired(e,'fixture termination evidence') THEN RAISE EXCEPTION 'recover'; END IF;
 IF ppm_workload_review.claim() IS NOT NULL THEN RAISE EXCEPTION 'recovery observation'; END IF;
 UPDATE ppm_workload_review.gate SET released_xid='1'::xid8;
 PERFORM ppm_workload_review.claim();
 IF (SELECT next_at<clock_timestamp()+interval '119 seconds' FROM ppm_workload_review.gate) THEN RAISE EXCEPTION 'short failure buffer'; END IF;
 FOR i IN 2..3 LOOP
 UPDATE ppm_workload_review.gate SET next_at=clock_timestamp()-interval '1 second';
 UPDATE ppm_workload_review.jobs SET ready_at=clock_timestamp()-interval '1 second' WHERE id='a';
 a:=ppm_workload_review.claim(); e:=(a->>'epoch')::bigint; tok:=(a->>'token')::uuid;
 IF a->>'id' IS DISTINCT FROM 'a' THEN RAISE EXCEPTION 'retry'; END IF;
 IF NOT ppm_workload_review.finish('a',e,tok,'failed') THEN RAISE EXCEPTION 'fail'; END IF;
 UPDATE ppm_workload_review.gate SET released_xid='1'::xid8;
 PERFORM ppm_workload_review.claim();
 END LOOP;
 IF NOT EXISTS(SELECT FROM ppm_workload_review.jobs WHERE id='a' AND status='quarantined' AND checkpoint=7 AND failures=3) THEN RAISE EXCEPTION 'quarantine'; END IF;
 IF has_function_privilege('ppm_review_worker','ppm_workload_review.recover_expired(bigint,text)','EXECUTE') OR
 has_table_privilege('ppm_review_worker','ppm_workload_review.gate','UPDATE') THEN RAISE EXCEPTION 'privileges'; END IF;
 RAISE NOTICE 'PASS: 1000 duplicate claims, null/invalid token, stale owner, priority, heartbeat, checkpoint bytes, cooldown, expiry, recovery audit, quarantine, privilege separation';
END $$;
ROLLBACK;
