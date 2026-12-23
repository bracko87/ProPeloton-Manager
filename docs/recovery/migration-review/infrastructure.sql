-- Candidate: apply only after checking target cron configuration.
DO $migration$
DECLARE j record;
BEGIN
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'market-ai-hourly-by-game-clock';
  PERFORM cron.alter_job(j.jobid, schedule := '8-59/15 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'transfer-refresh-market-alerts-v1';
  PERFORM cron.alter_job(j.jobid, schedule := '19 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'race-results-summary-notifications-v2';
  PERFORM cron.alter_job(j.jobid, schedule := '1-59/5 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'universal-race-release-supervisor-v1';
  PERFORM cron.alter_job(j.jobid, active := false);
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'refresh-market-values-if-new-game-month';
  PERFORM cron.alter_job(j.jobid, schedule := '2-59/5 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'game-control-center-incident-telemetry-5m';
  PERFORM cron.alter_job(j.jobid, schedule := '3-59/5 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'propeloton_checkpoint_transfer_cleanup_15m';
  PERFORM cron.alter_job(j.jobid, schedule := '11-59/15 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'community-vote-maintenance-v1';
  PERFORM cron.alter_job(j.jobid, schedule := '4-59/15 * * * *');
  SELECT jobid INTO STRICT j FROM cron.job WHERE jobname = 'ppm-automatic-resource-maintenance-hourly';
  PERFORM cron.alter_job(j.jobid, schedule := '49 * * * *');
  UPDATE public.system_monitor_processes SET is_enabled=false, description='Intentionally disabled redundant supervisor; independent recovery and publication jobs remain monitored.', updated_at=now() WHERE source_ref='universal-race-release-supervisor-v1' AND is_enabled;
END $migration$;
