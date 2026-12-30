# Race database load stability v1 — private review

This PostgreSQL-only candidate is not a production migration. Keep Version I active. Do not execute install.sql on production until approval, an idle-window check, and current source fingerprints are confirmed. The install and rollback are transactional and fail closed on source drift. Production snapshot was read on 30 December 2026 CET. The initial notification marker backfill is one potentially expensive read of the published history (production simulation table 689 MB); use a quiet window and monitor it. No race data is deleted, no checkpoint payload is altered, no infrastructure upgrade.

Changes:
- Calculate planned stage starts from the same existing fields once per date-bounded candidate, preserving the original exact timestamp tests and order. The original planned-start function remains unchanged.
- Shared transaction advisory lock and a 45-second successful-result cache ONLY for the same game timestamp, used by guard and scheduled watchdog (jobs 133 and 60); schedules stay unchanged. Manual original watchdog remains available. If game time changes or the previous operation fails, reprocess.
- Private notification ledger, initially seeded from authoritative legacy JSON marker. Keep legacy marker on successful publication; lock the simulation row and recheck marker before notification. No deletion of existing sporting results or notification markers. Rollback reverts functions/cron and drops only new private metadata.
- No checkpoint pacing changes in this candidate; the separate checkpoint dispatch timeout risk remains unresolved.

## Private regression
PostgreSQL 17.6 with synthetic 1,762-stage fixture, 139 runs with 128 KiB pseudo-random payloads, local only. Stubbed downstream operations, no production data or live network. Check results.txt for the exact run. The guard path and empty notification scan improve; pending notification write batches cost more on this fixture, so production benefit must be verified, not assumed. No production RAM/CPU measurement. Before release, review the live source drift preflight, ensure cron 60/94/133 are idle, confirm game clock and race runs healthy. After install monitor timeouts, restarts, actual deadline and notification delivery, and query block reads. Rollback only after verifying the installed source is unchanged.

To reproduce on Windows: from this directory set PG_BIN to your local PostgreSQL 17 bin directory and run node test.mjs (requires pg Node package). It creates a new temporary loopback-only PG instance on port 55683 and removes it. No production credentials are used. Do not point the regression at an existing DB.
