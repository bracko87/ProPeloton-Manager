# Youth allocation stability v1 — concurrency-reviewed candidate

**Review branch only. Do not run against production without explicit approval.**

## Changes
- Both clock callers defer expensive youth allocation to a private pg_cron job on odd real-time minutes. It polls the authoritative game date, uses a persisted singleton and runs once per observed game date, promptly for pending due human applications, and retries underfilled fields after 6 game hours.
- Lineup preparation, youth race runtime and the youth health check share the worker's nonblocking advisory lock on the hourly path. The daily path similarly gates lineup and race runtime. Direct calls to the existing race-runtime function also respect the lock. When busy, only youth processing is deferred; the main clock continues. The next eligible tick catches due stages using the existing scheduled timestamp and cancellation rules. No concurrent cancellation on half-prepared lineups.
- The worker yields to scheduled stages due now or within the next ten game minutes. A genuinely stuck overdue stage can defer new allocation until race runtime is recovered; monitor this condition. Preserve membership, budgets, human priority, team limits and race calendar. No retroactive application insertion for already passed dates; audit missed deadlines after a long outage.
- Pause flags respected. Caught allocation errors back off 10 real minutes; timeout/disconnect still rolls back the transaction (cron logs failures; next tick may retry). Statement and lock timeouts bound the job. Direct runtime, hourly, daily and allocator definition hashes are checked before install. No new public worker permissions.
- Rollback restores all three original modified routine bodies, checks for drift and running worker, and removes only the named new job and private worker/state.

## Private tests (29 December 2026)
Run from this directory. For an empty local machine, install pinned dependencies:
```sh
npm install --no-audit --no-fund @electric-sql/pglite@0.3.15 embedded-postgres@17.6.0-beta.15 pg@8.16.3
node test.mjs
node concurrency.mjs
```
The second test starts a new disposable PostgreSQL 17.6 cluster on loopback port 55491 only; no connection to production. On Linux x64 it ran successfully. Windows was not tested; if needed use a native local PostgreSQL instance or adapt the executable path. Tests clean up their isolated cluster. No paid infrastructure.

- 13 embedded PostgreSQL fixture checks passed.
- Native PostgreSQL 17.6: 463 academies, 398 active AI, 24 races; 100 baseline and 100 optimized clock transactions. 200 concurrent player-style reads while a separate uncommitted worker owns a real race row and advisory lock. Actual production caller, allocation orchestration, runtime and underfilled-race cancellation bodies used.
- During contention all 100 ticks deferred only youth runtime, actual race status remained scheduled, then the deferred stage completed after valid lineups committed. A genuinely underfilled fixture race still cancelled. Due human application fixture, worker failure/backoff, actual native server stop/restart during in-flight allocation and rollback all passed.
- See native-results.txt for the latest measured results. Timings are fixture measurements with deliberately simulated load, not a production speedup promise. The underlying team selection, player reads, stage simulation, lineup eligibility and pg_cron scheduler delivery are test doubles; not a full production clone. The test does not certify all live interactions or eliminate all possible outages. Daily membership/budget updates are not completely covered for all production row-lock interactions. Youth stages may execute a few ticks late if a worker is in flight; scheduled start metadata and actual cutoff rules remain unchanged.

## Before installation
Do not use a production migration path automatically. Review candidate and apply in approved quiet window only after explicit authorization. Check clock, worker state, actual pg_cron status, youth start lists/decisions/stages, and player API timeouts against baseline. If further production-like integration is required, restore a private recent sanitized schema/data snapshot and execute the same checks against it. Rollback if clock fails, race deadlines/cancellations regress, or error rates rise.
```sql
SELECT * FROM private.ppm_youth_allocation_worker_state_v1;
SELECT j.jobname,r.status,r.start_time,r.end_time,r.return_message
FROM cron.job j JOIN cron.job_run_details r USING(jobid)
WHERE j.jobname='ppm-youth-allocation-worker-v1' ORDER BY r.start_time DESC LIMIT 20;
```
