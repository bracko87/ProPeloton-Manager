-- Production-only operation. Strict prerequisites required; do not run during fresh bootstrap.
DO $migration$
DECLARE j record; p record;
BEGIN
  IF (SELECT count(*) FROM cron.job WHERE jobname IN ('universal-race-stage-runner-supabase-v1','race-engine-due-stage-watchdog-v1','universal-race-calculation-survival-v1','universal-race-publication-retry-v1','universal-race-calculation-guard-v1') AND active) <> 5 THEN
    RAISE EXCEPTION 'Independent production recovery controllers not verified';
  END IF;
  FOR p IN SELECT * FROM (VALUES
    ('market-ai-hourly-by-game-clock','*/15 * * * *','8-59/15 * * * *'),
    ('transfer-refresh-market-alerts-v1','15 * * * *','19 * * * *'),
    ('race-results-summary-notifications-v2','*/5 * * * *','1-59/5 * * * *'),
    ('refresh-market-values-if-new-game-month','*/5 * * * *','2-59/5 * * * *'),
    ('game-control-center-incident-telemetry-5m','*/5 * * * *','3-59/5 * * * *'),
    ('propeloton_checkpoint_transfer_cleanup_15m','*/15 * * * *','11-59/15 * * * *'),
    ('community-vote-maintenance-v1','*/15 * * * *','4-59/15 * * * *'),
    ('ppm-automatic-resource-maintenance-hourly','45 * * * *','49 * * * *')
  ) AS schedules(name,old_schedule,new_schedule) LOOP
    SELECT jobid,schedule,active INTO STRICT j FROM cron.job WHERE jobname=p.name;
    IF NOT j.active OR j.schedule NOT IN (p.old_schedule,p.new_schedule) THEN RAISE EXCEPTION 'Unexpected cron configuration: %',p.name; END IF;
    IF j.schedule<>p.new_schedule THEN PERFORM cron.alter_job(j.jobid,schedule:=p.new_schedule); END IF;
  END LOOP;
  SELECT jobid,active INTO STRICT j FROM cron.job WHERE jobname='universal-race-release-supervisor-v1';
  IF j.active THEN PERFORM cron.alter_job(j.jobid,active:=false); END IF;
  UPDATE public.system_monitor_processes SET is_enabled=false, description='Intentionally disabled redundant supervisor; independent recovery and publication jobs remain monitored.', updated_at=now() WHERE process_key='cron:universal-race-release-supervisor-v1' AND is_enabled;
  IF NOT EXISTS (SELECT 1 FROM public.system_monitor_processes WHERE process_key='cron:universal-race-release-supervisor-v1' AND NOT is_enabled) THEN RAISE EXCEPTION 'Supervisor monitor not verified'; END IF;
END $migration$;
