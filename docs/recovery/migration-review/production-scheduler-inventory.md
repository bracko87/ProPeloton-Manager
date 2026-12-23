# Production scheduler inventory

Read-only production snapshot, 2026-12-23. Documentation only; do not execute commands in CI. HTTP worker command intentionally excluded. Historical reconstruction tracked in #341.

| Job | Schedule | Active | Command |
|---|---|---|---|
| community-vote-maintenance-v1 | `4-59/15 * * * *` | true | `SET ROLE service_role; SELECT public.community_vote_maintenance_v1(200);` |
| game-control-center-incident-telemetry-5m | `3-59/5 * * * *` | true | `select control_center_private.send_incident_telemetry_v1();` |
| market-ai-hourly-by-game-clock | `8-59/15 * * * *` | true | `select public.run_hourly_market_ai_jobs_guarded_v1();` |
| ppm-automatic-resource-maintenance-hourly | `49 * * * *` | true | `SELECT private.ppm_run_automatic_resource_maintenance_v1();` |
| propeloton_checkpoint_transfer_cleanup_15m | `11-59/15 * * * *` | true | `select control_center_private.cleanup_completed_race_transfer_chunks_v1(500);` |
| race-engine-due-stage-watchdog-v1 | `*/15 * * * *` | true | `select public.race_engine_due_stage_watchdog_run_v1();` |
| race-results-summary-notifications-v2 | `1-59/5 * * * *` | true | `select public.process_due_race_results_summary_notifications_v1();` |
| refresh-market-values-if-new-game-month | `2-59/5 * * * *` | true | `select public.refresh_market_values_if_new_game_month();` |
| transfer-refresh-market-alerts-v1 | `19 * * * *` | true | `select public.transfer_refresh_market_alerts_v1();` |
| universal-race-calculation-guard-v1 | `*/5 * * * *` | true | `select public.universal_race_calculation_guard_v1();` |
| universal-race-calculation-survival-v1 | `*/5 * * * *` | true | `select public.universal_race_stage_survival_recover_v1();` |
| universal-race-publication-retry-v1 | `*/5 * * * *` | true | `select public.universal_race_stage_retry_due_publications_v1(20);` |
| universal-race-release-supervisor-v1 | `*/2 * * * *` | false | `select public.universal_race_release_supervisor_v1();` |
| universal-race-stage-runner-supabase-v1 | `* * * * *` | true | `[restricted command; review separately]` |
