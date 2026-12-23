-- Local CI only. Include inside a transaction that MUST roll back.
-- Never commit these registrations: SQL controllers may contact external services.
-- HTTP runner is intentionally inert; production HTTP configuration remains unverified.
DO $local$
DECLARE j record;
BEGIN
 IF inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet AND inet_server_addr() IS DISTINCT FROM '::1'::inet THEN
   -- Docker PostgreSQL uses a bridge address; require explicit local test marker below instead.
   IF current_setting('recovery.local_test',true) IS DISTINCT FROM 'on' THEN RAISE EXCEPTION 'Local test marker required'; END IF;
 END IF;
 IF current_setting('recovery.local_test',true) IS DISTINCT FROM 'on' THEN RAISE EXCEPTION 'Local test marker required'; END IF;
 FOR j IN SELECT * FROM (VALUES
 ('community-vote-maintenance-v1','4-59/15 * * * *','SET ROLE service_role; SELECT public.community_vote_maintenance_v1(200);','public.community_vote_maintenance_v1(integer)'),
 ('game-control-center-incident-telemetry-5m','3-59/5 * * * *','SELECT control_center_private.send_incident_telemetry_v1();','control_center_private.send_incident_telemetry_v1()'),
 ('market-ai-hourly-by-game-clock','8-59/15 * * * *','SELECT public.run_hourly_market_ai_jobs_guarded_v1();','public.run_hourly_market_ai_jobs_guarded_v1()'),
 ('ppm-automatic-resource-maintenance-hourly','49 * * * *','SELECT private.ppm_run_automatic_resource_maintenance_v1();','private.ppm_run_automatic_resource_maintenance_v1()'),
 ('propeloton_checkpoint_transfer_cleanup_15m','11-59/15 * * * *','SELECT control_center_private.cleanup_completed_race_transfer_chunks_v1(500);','control_center_private.cleanup_completed_race_transfer_chunks_v1(integer)'),
 ('race-engine-due-stage-watchdog-v1','*/15 * * * *','SELECT public.race_engine_due_stage_watchdog_run_v1();','public.race_engine_due_stage_watchdog_run_v1()'),
 ('race-results-summary-notifications-v2','1-59/5 * * * *','SELECT public.process_due_race_results_summary_notifications_v1();','public.process_due_race_results_summary_notifications_v1()'),
 ('refresh-market-values-if-new-game-month','2-59/5 * * * *','SELECT public.refresh_market_values_if_new_game_month();','public.refresh_market_values_if_new_game_month()'),
 ('transfer-refresh-market-alerts-v1','19 * * * *','SELECT public.transfer_refresh_market_alerts_v1();','public.transfer_refresh_market_alerts_v1()'),
 ('universal-race-calculation-guard-v1','*/5 * * * *','SELECT public.universal_race_calculation_guard_v1();','public.universal_race_calculation_guard_v1()'),
 ('universal-race-calculation-survival-v1','*/5 * * * *','SELECT public.universal_race_stage_survival_recover_v1();','public.universal_race_stage_survival_recover_v1()'),
 ('universal-race-publication-retry-v1','*/5 * * * *','SELECT public.universal_race_stage_retry_due_publications_v1(20);','public.universal_race_stage_retry_due_publications_v1(integer)'),
 ('universal-race-release-supervisor-v1','*/2 * * * *','SELECT public.universal_race_release_supervisor_v1();','public.universal_race_release_supervisor_v1()')
 ) AS x(name,schedule,command,signature) LOOP
 IF to_regprocedure(j.signature) IS NULL THEN RAISE EXCEPTION 'Missing function: %',j.signature; END IF;
 PERFORM cron.schedule(j.name,j.schedule,j.command);
 END LOOP;
 PERFORM cron.schedule('universal-race-stage-runner-supabase-v1','* * * * *','SELECT 1');
END $local$;
