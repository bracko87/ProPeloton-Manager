-- REVIEW ONLY: separate installation after disposable integration checks and production approval.
-- Existing deadline processor also performs the final check. This minute cadence
-- gives each transfer conflict a preflight in the five game minutes before lock.
-- The same advisory lock prevents overlaps with the existing deadline worker.
BEGIN;
SELECT cron.schedule('ppm-prelock-transfer-startlist-v1','* * * * *',
  'select private.ppm_process_prelock_transfer_checks_v1();');
COMMIT;
