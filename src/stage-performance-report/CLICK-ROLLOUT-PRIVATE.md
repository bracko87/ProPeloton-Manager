# Stage report click-only rollout — PRIVATE HOLD
The approved report layout is unchanged. This package is not a production migration or deployment.
The current production cache-only pilot intentionally remains available until activation is explicitly approved. The new Edge entry point is disabled unless PPM_STAGE_REPORT_CLICK_ENABLED=true.

## Local verification
From repository root, install the pinned test-only PostgreSQL WASM dependency in the working copy (do not change package.json or lockfile):
```
npm install --no-save --package-lock=false @electric-sql/pglite@0.6.4
node src/stage-performance-report/click-integration.mjs
node --test src/stage-performance-report/runLeasedReport.test.mjs
npm run build
```
The integration test creates an in-memory PostgreSQL database with fixture roles and official results, never connects to production. It uses the actual candidate SQL, actual evidence assembler and scoped claim. The actual live schema/gateway and Edge function runtime still need local full-project rehearsal. Fixture wallet is a mock of the existing idempotent debit; no actual wallet changes.

## Review/activation order (not authorized for production)
In a disposable local Supabase database with current schema and the existing pilot migration, install the review SQL in this order, only after preflighting all referenced functions/columns and grants:
1. storage-review.sql, jobs-review.sql, retention-review.sql, lease-review.sql
2. click-lease-completion-review.sql, lease-deferral-review.sql, click-lease-evidence-review.sql
3. publication-clock-review.sql (table only; no publication hook or trigger)
4. on-demand-access-v2-review.sql
5. click-claim-review.sql
6. adopt-pilot-cache-review.sql
Use a single transaction for activation (strip individual BEGIN/COMMIT and set lock/statement limits). Do not wire scheduler-cycle, scheduler-transport, scheduler-wiring, publication-hook, or eager admission. Do not install the optional global worker claim for click-only operation. No changes to race tables, scheduler or optimizer. Source authority is the existing official results reveal timestamp. Private test fixtures use game time rather than wall time.
Serve the click Edge function locally with authenticated user JWT and service role confined to server-side adapter; enable the feature only in the local environment. Verify actual official races, free/Premium boundaries, denied other-team/guest access, no debit on failure, and optimizer gate under load before any live approval. Rate limit allows one generation globally per two real minutes and defers for existing critical/optimization work. Repeated manual access to cached reports is free if already entitled.
The old pilot remains stored and read only; adoption copies existing eligible cache rows, with exact official expiry, without generating reports. Never charge for pending/failed generation.

The rollout scope defaults closed: the adoption script allowlists only the team(s) already in the explicitly approved pilot cache. General availability requires a separate approved change to private.stage_report_rollout_v2.allow_all. The integration test verifies a second real participant fixture is denied in pilot mode and eligible in all-team mode.

For normal localhost game use scripts/start-stage-report-local.ps1, with the authorized project's legacy service_role key entered only in the local hidden prompt. It starts loopback-only game and worker, never deploys. The optional block_critical marker persists after cooldown; the actual scheduler guard is pending_buffer=0, next_at<=clock_timestamp(), matching server start plus all existing background/emergency checks. No change to scheduler state or function.

## Visible player-demand retry
After an explicit request is persisted, the open visible report page waits with an indeterminate spinner and checks the existing request after 30, 60 and then 120 seconds (plus up to five seconds jitter). A generation failure uses a five-minute retry delay. A hidden or closed page stops the timer; reopening resumes the saved request. Actual connection errors require a manual retry. Automatic checks never confirm coin charges, generate unrequested reports, or alter the existing global scheduler, emergency gate, two-minute generation cooldown, or single active lease. This is not a new P1 scheduler lane; no background capacity override. The current localhost pilot remains LECO-only; no live changes or hosted deployment.
