# Youth allocation stability v1

Production evidence: allocation is called by run_hourly_game_processors_v1(boolean) and process_youth_race_day_v1(date). Job 14 runs every minute. Allocation averaged 11.1 seconds and peaked at 98.9 seconds.

Implementation requirements: replace synchronous allocation calls with durable work requests; separate cron worker, single-flight advisory lock, bounded retries, game-date catch-up and deadline-aware human application handling. Keep existing race runtime and daily membership/calendar/budget initialization. Verify ordering and all callers before replacing functions. AI field filling should skip full fields and avoid repeated unsuccessful scans until relevant state changes or bounded retry. Preserve human priority, team limits and existing permissions. Do not deploy until private regression tests pass. No compute upgrade.

Tests: clock advances with allocation worker slow or failed; both callers enqueue; duplicate requests coalesce; missed game dates recover; human applications and lineups meet deadlines; race runtime and budgets unchanged; worker failure retries; rollback restores original functions and removes new cron safely.
