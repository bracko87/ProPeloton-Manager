-- Disposable review environment ONLY. No production objects are touched.
BEGIN;
DROP SCHEMA ppm_workload_review CASCADE;
DROP ROLE ppm_review_worker,ppm_review_coordinator,ppm_review_supervisor;
COMMIT;
