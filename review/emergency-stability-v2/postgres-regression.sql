\set ON_ERROR_STOP on
-- Run ONLY against a disposable local PostgreSQL database.
BEGIN;
CREATE TEMP TABLE phantom_jobs(jobid bigint PRIMARY KEY,jobname text);
CREATE TEMP TABLE phantom_runs(runid bigint PRIMARY KEY,jobid bigint,start_time timestamptz,status text,return_message text);
CREATE TEMP TABLE phantom_monitors(source_ref text PRIMARY KEY,is_enabled boolean);
INSERT INTO phantom_jobs SELECT i,'job-'||i FROM generate_series(1,74)i;
INSERT INTO phantom_monitors SELECT 'job-'||i,true FROM generate_series(1,38)i;
INSERT INTO phantom_monitors VALUES('never-ran',true),('job-70',false);
INSERT INTO phantom_runs
SELECT i,1+(i%74),timestamptz '2026-12-01 00:00+00'+(i/148)*interval '1 minute',
 case when i%101=0 then 'failed' else 'succeeded' end,
 case when i%101=0 then 'server restarted' else 'ok' end
FROM generate_series(1,70000)i;
INSERT INTO phantom_runs VALUES(70001,1,null,'failed','not started');
ANALYZE phantom_jobs;
ANALYZE phantom_runs;
ANALYZE phantom_monitors;
-- Reference result, tie-breaking latest deterministically and skipping an equal-timestamp previous.
CREATE TEMP TABLE expected AS
SELECT m.source_ref,l.runid latest_runid,l.status latest_status,l.start_time latest_start_time,p.status previous_status
FROM phantom_monitors m
LEFT JOIN LATERAL (
 SELECT d.* FROM phantom_runs d JOIN phantom_jobs j USING(jobid)
 WHERE j.jobname=m.source_ref AND d.start_time IS NOT NULL
 ORDER BY d.start_time DESC,d.runid DESC LIMIT 1
) l ON true
LEFT JOIN LATERAL (
 SELECT d.* FROM phantom_runs d JOIN phantom_jobs j USING(jobid)
 WHERE j.jobname=m.source_ref AND d.start_time<l.start_time
 ORDER BY d.start_time DESC,d.runid DESC LIMIT 1
) p ON true
WHERE m.is_enabled;
CREATE TEMP TABLE actual AS
WITH unique_times AS (
 SELECT DISTINCT ON(j.jobname,d.start_time) j.jobname,d.start_time,d.runid
 FROM phantom_runs d JOIN phantom_jobs j USING(jobid)
 WHERE d.start_time IS NOT NULL AND EXISTS (SELECT 1 FROM phantom_monitors m WHERE m.is_enabled AND m.source_ref=j.jobname)
 ORDER BY j.jobname,d.start_time DESC,d.runid DESC
), ranked AS (
 SELECT jobname,runid,row_number() OVER(PARTITION BY jobname ORDER BY start_time DESC) rn FROM unique_times
), ids AS (
 SELECT jobname,max(runid) FILTER(WHERE rn=1) latest_id,max(runid) FILTER(WHERE rn=2) previous_id
 FROM ranked WHERE rn<=2 GROUP BY jobname
)
SELECT m.source_ref,l.runid latest_runid,l.status latest_status,l.start_time latest_start_time,p.status previous_status
FROM phantom_monitors m LEFT JOIN ids ON ids.jobname=m.source_ref
LEFT JOIN phantom_runs l ON l.runid=ids.latest_id
LEFT JOIN phantom_runs p ON p.runid=ids.previous_id WHERE m.is_enabled;
DO $$
BEGIN
 IF EXISTS ((SELECT * FROM expected EXCEPT SELECT * FROM actual) UNION ALL (SELECT * FROM actual EXCEPT SELECT * FROM expected)) THEN RAISE EXCEPTION 'Watchdog equivalence failed'; END IF;
 IF (SELECT count(*) FROM actual)<>39 THEN RAISE EXCEPTION 'Monitored jobs missing'; END IF;
 RAISE NOTICE 'PASS: 70,001 history rows / 74 cron jobs / 39 enabled monitored sources; latest/previous parity, duplicate times and missing jobs';
END
$$;
-- Use a temporary mock lease table to verify policy, not production stage objects.
CREATE TEMP TABLE phantom_leases(stage int,step int,status text,lease_token uuid,lease_expires_at timestamptz);
INSERT INTO phantom_leases VALUES(1,8,'running',gen_random_uuid(),clock_timestamp()+interval '90s'),(2,7,'pending',null,null),(3,3,'pending',null,null);
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM phantom_leases s WHERE s.stage=2 AND (s.step<7 OR NOT EXISTS(
  SELECT 1 FROM phantom_leases a WHERE a.status='running' AND a.step>=7 AND a.lease_token IS NOT NULL AND a.lease_expires_at>=clock_timestamp()
 ))) THEN RAISE EXCEPTION 'Heavy claim not deferred'; END IF;
 IF NOT EXISTS (SELECT 1 FROM phantom_leases s WHERE s.stage=3 AND (s.step<7 OR NOT EXISTS(
  SELECT 1 FROM phantom_leases a WHERE a.status='running' AND a.step>=7 AND a.lease_token IS NOT NULL AND a.lease_expires_at>=clock_timestamp()
 ))) THEN RAISE EXCEPTION 'Light claim incorrectly deferred'; END IF;
 UPDATE phantom_leases SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE stage=1;
 IF NOT EXISTS (SELECT 1 FROM phantom_leases s WHERE s.stage=2 AND (s.step<7 OR NOT EXISTS(
  SELECT 1 FROM phantom_leases a WHERE a.status='running' AND a.step>=7 AND a.lease_token IS NOT NULL AND a.lease_expires_at>=clock_timestamp()
 ))) THEN RAISE EXCEPTION 'Expired lease did not release'; END IF;
 RAISE NOTICE 'PASS: heavy lease protected; light claim allowed; expiry recovers';
END
$$;
ROLLBACK;
