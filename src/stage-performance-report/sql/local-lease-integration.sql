\set ON_ERROR_STOP on
SELECT current_database()='ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\quit 1
\endif
-- All fixture changes, including candidate DDL, roll back.
BEGIN;
ALTER TABLE public.race_stage_team_reports ADD COLUMN expires_game_at timestamp NOT NULL;
ALTER TABLE public.race_stage_team_report_jobs ADD COLUMN expires_game_at timestamp NOT NULL, ADD COLUMN lease_token uuid, ADD COLUMN lease_until timestamptz;
CREATE UNIQUE INDEX report_job_single_lease_idx ON public.race_stage_team_report_jobs ((true)) WHERE lease_token IS NOT NULL;
CREATE SCHEMA ppm_global_background_private;
CREATE FUNCTION ppm_global_background_private.background_allowed() RETURNS boolean LANGUAGE sql AS $$ SELECT true $$;
CREATE FUNCTION public._get_current_game_clock_ts() RETURNS timestamp LANGUAGE sql AS $$ SELECT timestamp '2000-02-05 12:00:00' $$;
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY,is_anonymous boolean);
ALTER TABLE public.clubs ADD COLUMN owner_user_id uuid, ADD COLUMN deleted_at timestamptz, ADD COLUMN is_ai boolean;
CREATE TABLE public.race_operations_stage_status_v1(stage_id uuid,race_id uuid,calculation_run_id uuid,results_published boolean,completion_status text,calculation_status text,is_cancelled boolean);
CREATE TABLE public.race_stage_results(stage_id uuid,race_id uuid,team_id uuid,simulation_run_id uuid);
-- Load candidate functions without their outer BEGIN/COMMIT using psql shell-independent fixture generation in the companion Node test instead.
ROLLBACK;
\echo Fixture preflight passed; run local-lease-integration.mjs for actual assertions.
