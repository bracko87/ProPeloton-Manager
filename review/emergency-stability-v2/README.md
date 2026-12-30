# Emergency stability v2 — controlled review only

Do not merge or deploy this branch before approval and regression gates. The public GitHub repository contains only the client source, generic pacing helper, and synthetic regression tests. The exact deployed SQL definitions and version-specific Edge entrypoints are in the owner's private review ZIP; do not copy them into the public repository.

## Tests
- `npm ci && node --experimental-strip-types --test review/emergency-stability-v2/public-regression.test.mjs && npm run build`
- Run `postgres-regression.sql` only in a local disposable PostgreSQL database. This synthetic test checks watchdog lookup parity for 70,001 rows and the lease predicate, not the full PPM database migration.
- Private ZIP adds guarded SQL install/rollback and exact live Edge patches (safe-resume v97, recovery v2). Full private-schema migration/concurrency and staging Edge checks remain required.

## Installation sequence (only after separate authorization)
1. Verify main HEAD, live function definitions and cron schedule against the private package. Abort if drift.
2. Run the synthetic tests, private full schema migration/rollback and frontend build; validate authorized and denied club reads, deadlines, race queue and retry recovery. Never load-test production.
3. Install SQL in a single transaction using the guarded script. Verify old single-rider RPC still works and new club-wide snapshot authorization. Existing mutations unchanged.
4. Deploy the two Edge patches only from their exact live bundles, preserving every other file; wait for active heavy steps to drain before changing workers. Verify version pins, payloads, and accepted results. Do not deploy GitHub main's older race workers.
5. Deploy reviewed frontend to Netlify; verify one club snapshot request per rendered collection and coalesced refresh. Monitor connection pressure, API timeouts, last database restart, queue age and due stage processing.
6. Rollback: restore exact prior Edge entrypoints and frontend; run guarded SQL rollback, keeping read-only compatibility RPC until older clients drain. Do not delete race data or reset the clock.
