-- FUTURE APPROVED ROLLBACK ONLY. Remove worker env switch first.
-- Disables additional capture without modifying active race/report workers or deleting data.
BEGIN;
SET LOCAL lock_timeout='100ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF to_regprocedure('private.stage_report_auto_capture_enabled_v1()') IS NULL OR NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id<>'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 THEN RAISE EXCEPTION 'LECO capture pilot required'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION private.stage_report_auto_capture_enabled_v1() RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$ SELECT false $$;
COMMIT;
