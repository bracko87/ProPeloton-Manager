\set ON_ERROR_STOP on
SELECT current_database()='ppm_stage_report_test' AS safe_db \gset
\if :safe_db
\else
\quit 1
\endif
BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0));
\echo LOCK HELD for 90 seconds - run security-concurrency-test.sql in second CMD
SELECT pg_sleep(90);
ROLLBACK;
\echo LOCK RELEASED
