-- Run on staging PostgreSQL, e.g. psql -v ON_ERROR_STOP=1 -f this-file.sql.
-- No persistent objects or game data are modified.
DO $test$
DECLARE
  v_job_to_restore record;
  v_count integer := 0;
BEGIN
  IF EXISTS (
    SELECT 1 FROM (VALUES (1,'job-a')) AS s(job_id,job_name)
    LEFT JOIN (VALUES (1,'job-a')) AS release_job(jobid,jobname)
      ON release_job.jobid=s.job_id
    WHERE release_job.jobid IS NULL OR release_job.jobname IS DISTINCT FROM s.job_name
  ) THEN RAISE EXCEPTION 'Matching snapshot incorrectly rejected'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM (VALUES (1,'job-a'),(2,'job-b')) AS s(job_id,job_name)
    LEFT JOIN (VALUES (1,'job-a')) AS release_job(jobid,jobname)
      ON release_job.jobid=s.job_id
    WHERE release_job.jobid IS NULL OR release_job.jobname IS DISTINCT FROM s.job_name
  ) THEN RAISE EXCEPTION 'Missing job incorrectly accepted'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM (VALUES (1,'job-a')) AS s(job_id,job_name)
    LEFT JOIN (VALUES (1,'wrong-name')) AS release_job(jobid,jobname)
      ON release_job.jobid=s.job_id
    WHERE release_job.jobid IS NULL OR release_job.jobname IS DISTINCT FROM s.job_name
  ) THEN RAISE EXCEPTION 'Renamed job incorrectly accepted'; END IF;
  FOR v_job_to_restore IN SELECT job_id FROM (VALUES (1),(2)) AS s(job_id)
  LOOP
    v_count := v_count + 1;
  END LOOP;
  IF v_count <> 2 THEN RAISE EXCEPTION 'Restore iteration failed'; END IF;
END;
$test$;
