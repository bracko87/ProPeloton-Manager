\set ON_ERROR_STOP on
SELECT current_database() = 'ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\echo Refusing to run outside ppm_stage_report_test
\quit 1
\endif
BEGIN;
CREATE TABLE public.clubs(id uuid PRIMARY KEY);
CREATE TABLE public.race_stage_simulation_runs(id uuid PRIMARY KEY,status text);
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN BYPASSRLS; END IF;
END $$;
COMMIT;
\ir storage-review.sql
\ir jobs-review.sql
BEGIN;
INSERT INTO public.clubs VALUES ('00000000-0000-4000-8000-000000000001');
INSERT INTO public.race_stage_simulation_runs VALUES ('00000000-0000-4000-8000-000000000002','completed');
INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data)
VALUES ('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002',1,'{"teamId":"00000000-0000-4000-8000-000000000001","reportVersion":1}');
DO $$ BEGIN
 IF has_table_privilege('anon','public.race_stage_team_reports','SELECT') OR has_table_privilege('authenticated','public.race_stage_team_reports','SELECT') THEN RAISE EXCEPTION 'report access leak'; END IF;
 IF has_table_privilege('anon','public.race_stage_team_report_jobs','SELECT') OR has_table_privilege('authenticated','public.race_stage_team_report_jobs','SELECT') THEN RAISE EXCEPTION 'job access leak'; END IF;
 IF NOT has_table_privilege('service_role','public.race_stage_team_reports','INSERT') THEN RAISE EXCEPTION 'service grant missing'; END IF;
 IF (SELECT count(*) FROM public.race_stage_team_reports)<>1 THEN RAISE EXCEPTION 'storage failed'; END IF;
 RAISE NOTICE 'PASS: report storage and role grants';
END $$;
INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data)
SELECT race_id,stage_id,team_id,simulation_run_id,report_version,report_data FROM public.race_stage_team_reports ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.race_stage_team_reports)<>1 THEN RAISE EXCEPTION 'duplicate report'; END IF;
 RAISE NOTICE 'PASS: duplicate report prevention';
END $$;
INSERT INTO public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version)
SELECT race_id,stage_id,team_id,simulation_run_id,report_version FROM public.race_stage_team_reports;
SAVEPOINT retry_test;
UPDATE public.race_stage_team_report_jobs SET attempts=1;
ROLLBACK TO retry_test;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE attempts<>0) THEN RAISE EXCEPTION 'rollback failed'; END IF;
 RAISE NOTICE 'PASS: queue transaction rollback';
END $$;
UPDATE public.race_stage_team_report_jobs SET attempts=3,status='failed';
DO $$ BEGIN
 BEGIN
 UPDATE public.race_stage_team_report_jobs SET status='pending';
 RAISE EXCEPTION 'retry constraint failed';
 EXCEPTION WHEN check_violation THEN NULL;
 END;
 RAISE NOTICE 'PASS: retry limit constraint';
END $$;
ROLLBACK;
