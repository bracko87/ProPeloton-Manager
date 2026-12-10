-- Production repair applied 2026-12-10 06:35 UTC; fresh-install guard below avoids recreating historical launch machinery.
DO $repair$
DECLARE
  v_code text;
  v_fixed text;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('ppm-december-2026-release-v1')::bigint);
  IF pg_catalog.to_regprocedure('private.ppm_december_2026_release_tick_v1()') IS NULL THEN
    IF EXISTS (SELECT 1 FROM private.ppm_december_2026_release_control_v1 WHERE id=true) THEN
      RAISE EXCEPTION 'Release control exists but launch function is missing';
    END IF;
    RETURN;
  END IF;
  SELECT pg_catalog.pg_get_functiondef('private.ppm_december_2026_release_tick_v1()'::regprocedure) INTO v_code;
  IF strpos(v_code,'LEFT JOIN cron.job release_job ON release_job.jobid=s.job_id')>0
     AND strpos(v_code,'v_job_to_restore record;')>0 THEN
    RETURN;
  END IF;
  IF strpos(v_code,'  j record;')=0
     OR strpos(v_code,'LEFT JOIN cron.job j ON j.jobid=s.job_id')=0
     OR strpos(v_code,'(j.jobid IS NULL OR j.jobname IS DISTINCT FROM s.job_name)')=0
     OR strpos(v_code,'FOR j IN SELECT job_id')=0
     OR strpos(v_code,'job_id:=j.job_id')=0 THEN
    RAISE EXCEPTION 'Unexpected release function definition; refusing automatic repair';
  END IF;
  v_fixed:=replace(v_code,'  j record;','  v_job_to_restore record;');
  v_fixed:=replace(v_fixed,'LEFT JOIN cron.job j ON j.jobid=s.job_id','LEFT JOIN cron.job release_job ON release_job.jobid=s.job_id');
  v_fixed:=replace(v_fixed,'(j.jobid IS NULL OR j.jobname IS DISTINCT FROM s.job_name)','(release_job.jobid IS NULL OR release_job.jobname IS DISTINCT FROM s.job_name)');
  v_fixed:=replace(v_fixed,'FOR j IN SELECT job_id','FOR v_job_to_restore IN SELECT job_id');
  v_fixed:=replace(v_fixed,'job_id:=j.job_id','job_id:=v_job_to_restore.job_id');
  EXECUTE v_fixed;
END;
$repair$;
