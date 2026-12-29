\set ON_ERROR_STOP on
SELECT current_database()='ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\echo Wrong database
\quit 1
\endif
BEGIN;
SET LOCAL ROLE anon;
DO $$ BEGIN
 BEGIN PERFORM count(*) FROM public.race_stage_team_reports; RAISE EXCEPTION 'anon report access allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM count(*) FROM public.race_stage_team_report_jobs; RAISE EXCEPTION 'anon job access allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RAISE NOTICE 'PASS: anonymous role denied both tables';
END $$;
RESET ROLE;
SET LOCAL ROLE authenticated;
DO $$ BEGIN
 BEGIN PERFORM count(*) FROM public.race_stage_team_reports; RAISE EXCEPTION 'authenticated report access allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM count(*) FROM public.race_stage_team_report_jobs; RAISE EXCEPTION 'authenticated job access allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RAISE NOTICE 'PASS: authenticated role denied both tables';
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT count(*) FROM public.race_stage_team_reports;
SELECT count(*) FROM public.race_stage_team_report_jobs;
RESET ROLE;
DO $$ BEGIN
 IF (SELECT count(*) FROM pg_class WHERE oid IN ('public.race_stage_team_reports'::regclass,'public.race_stage_team_report_jobs'::regclass) AND relrowsecurity)<>2 THEN RAISE EXCEPTION 'RLS missing'; END IF;
 RAISE NOTICE 'PASS: RLS enabled on both tables';
END $$;
ROLLBACK;
-- Separate connections: use lock-holder.sql in another CMD window.
BEGIN;
DO $$ BEGIN
 IF pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RAISE EXCEPTION 'Expected contention: start lock-holder.sql first'; END IF;
 RAISE NOTICE 'PASS: independent worker cannot acquire held lock';
END $$;
ROLLBACK;
