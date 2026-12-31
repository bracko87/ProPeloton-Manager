\set ON_ERROR_STOP on
SELECT current_database()='ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\quit 1
\endif
BEGIN;
DO $$ BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RAISE EXCEPTION 'Lock still held'; END IF;
 RAISE NOTICE 'PASS: worker lock available after transaction rollback';
END $$;
ROLLBACK;
