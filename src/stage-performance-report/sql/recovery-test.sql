\set ON_ERROR_STOP on
SELECT current_database()='ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\quit 1
\endif
BEGIN;
INSERT INTO public.clubs VALUES ('00000000-0000-4000-8000-000000000011');
INSERT INTO public.race_stage_simulation_runs VALUES ('00000000-0000-4000-8000-000000000012','completed');
INSERT INTO public.race_stage_team_report_jobs(id,race_id,stage_id,team_id,simulation_run_id,report_version) VALUES ('00000000-0000-4000-8000-000000000015','00000000-0000-4000-8000-000000000013','00000000-0000-4000-8000-000000000014','00000000-0000-4000-8000-000000000011','00000000-0000-4000-8000-000000000012',1);
COMMIT;
BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0));
INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data)
SELECT race_id,stage_id,team_id,simulation_run_id,report_version,jsonb_build_object('teamId',team_id,'reportVersion',report_version) FROM public.race_stage_team_report_jobs WHERE id='00000000-0000-4000-8000-000000000015';
UPDATE public.race_stage_team_report_jobs SET status='completed' WHERE id='00000000-0000-4000-8000-000000000015';
-- Reconnecting closes the original session with an uncommitted transaction.
\connect ppm_stage_report_test
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.race_stage_team_reports WHERE team_id='00000000-0000-4000-8000-000000000011') THEN RAISE EXCEPTION 'partial report survived'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE id='00000000-0000-4000-8000-000000000015' AND status='pending' AND attempts=0) THEN RAISE EXCEPTION 'pending job lost'; END IF;
 RAISE NOTICE 'PASS: interrupted transaction rolled back and pending job survived';
END $$;
BEGIN;
DO $$ BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RAISE EXCEPTION 'abandoned lock'; END IF;
 RAISE NOTICE 'PASS: interrupted worker lock released';
END $$;
UPDATE public.race_stage_team_report_jobs SET attempts=1,next_attempt_at=now()+interval '5 minutes' WHERE id='00000000-0000-4000-8000-000000000015';
COMMIT;
\connect ppm_stage_report_test
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE id='00000000-0000-4000-8000-000000000015' AND status='pending' AND attempts=1 AND next_attempt_at>now()) THEN RAISE EXCEPTION 'retry not persisted'; END IF;
 RAISE NOTICE 'PASS: retry state persisted across connections';
END $$;
BEGIN;
DELETE FROM public.race_stage_team_report_jobs WHERE id='00000000-0000-4000-8000-000000000015';
DELETE FROM public.race_stage_simulation_runs WHERE id='00000000-0000-4000-8000-000000000012';
DELETE FROM public.clubs WHERE id='00000000-0000-4000-8000-000000000011';
COMMIT;
