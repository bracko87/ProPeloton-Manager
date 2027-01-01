# Lightweight on-demand report — LECO pilot, PRIVATE HOLD

This candidate does not change the race engine, publication, background scheduler, existing report RPCs, cron, coin wallet, notifications, or production worker. No automatic migration or hosted deployment. The existing localhost launcher remains unchanged unless `-Lightweight` is passed.

## Architecture
- New service-only atomic RPC `generate_lightweight_stage_report_v1` uses published official result rows, rider state scalars and incident rows. Exact LECO team/owner, existing pilot, official authority and publication, expiry and pending job are required. Missing historical operational-status row is allowed only with matching official authority/publication and non-cancelled stage.
- Existing report-only advisory lock, existing globally unique legacy lease index and report gate serialize generation with the existing clicked worker. The new path never obtains the shared scheduler SQL lane. Expired legacy lease recovery is bounded to one and consumes the existing retry attempt. A five-second cooldown is recorded after completion; cache reads do not consume generation slots. No retry loop or background jobs.
- No simulation summary, replay frames, checkpoints or full race plan is loaded. Field cap 512, team cap 16, incident cap 64, output cap 64 KiB. Existing indexes only. Short lock timeout and conservative active-client / connection pressure check before evidence and write. This is not a CPU/RAM guarantee; fixture timings are not production load testing.
- Actual LECO historical rider-state rows contain energy and fatigue, but no reliable phase-by-phase evidence; team-state rows were absent for the sampled stages and tactical scalar fields were zero. No phase outcomes, nutrition, equipment or recovery days will be invented. Results, recovery and incidents are shown; the UI explains coverage in all eight languages before a local coin decision and on the lightweight report. Already cached richer reports are preserved. Future full phase evidence would require a separately benchmarked compact projection at publication (not part of this stabilization-safe pilot).
- Existing 3/10-day rules and 3-coin confirmed unlock are unchanged. Cache expiry is logical; no new cleanup schedule. Physical expiry cleanup remains the existing maintenance concern (no deletion during active racing in this path).

## Evidence
Read-only catalog and evidence checks on three actual LECO stages (Marseille prologue 6 riders, Dubai stages 1 and 5 seven riders each): 20 official result/state matches. All have authoritative completed runs and publication flags. Dubai Stage 1's operational status row is absent; the durable official publication and authority remain valid. One indexed Dubai Stage 5 read executed in 0.845ms (16.601ms planning); all three scoped count/lookups executed in 13.210ms (2.260ms planning). These are individual read-only measurements, not end-to-end live latency or a load test; no user reports were generated.

## Private tests / reproduce
```
npm install --no-save --package-lock=false @electric-sql/pglite@0.6.4
node src/stage-performance-report/lightweight-integration.mjs
node src/stage-performance-report/click-integration.mjs
node --test scripts/stage-report-local-worker.test.mjs src/stage-performance-report/visibleQueueRetry.test.mjs
npm run build
```
Fixture tests simulate blocked legacy scheduler, load thresholds, owner isolation, publication/authority, missing status, cancellation, legacy active lease, five-second real wait, 3/10-day access, idempotent debit, large snapshot ignored, incident isolation and service-only grants. Existing bridge concurrency checks exercise 1, 5, 10 and 25 simultaneous requests.

## Localhost
Only after explicit approval and a safe guarded database activation of `sql/lightweight-on-demand-review.sql`:
```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\start-stage-report-local.ps1 -Lightweight
```
The legacy service-role key stays server-side; never paste it into chat. Open localhost:8000, use LECO, open previously completed eligible race/stage, check report source notice. Test two distinct eligible stages to observe cooldown and watch stability metrics. Do not execute SQL during a protected operation; no production deployment. Rollback: stop localhost, revoke execute and drop only the newly added pilot RPC/helper in a guarded transaction, leaving data, scheduler and legacy functions intact. Cached lightweight reports remain until expiry; do not delete live report data blindly.
