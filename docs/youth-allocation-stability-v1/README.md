# Youth allocation stability v1 — review only

**Do not run against production without approval.** Use an isolated copy/fixture first.

## Behavior
- Both identified allocation callers now defer the expensive allocator to a dedicated pg_cron job on odd real-time minutes (every 2 minutes). The job polls the authoritative game date and persists the last successful date/attempt in a private singleton, so no queue writes/locks are added to the clock.
- Allocation runs once on each observed game date, promptly for pending due human applications, and retries underfilled fields after 6 game hours. Existing allocation procedure and human priority/eligibility/team limits are unchanged, as are race runtime and calendar/budget setup. The light lineup preparation remains before runtime when the shared advisory lock can be acquired without waiting. The worker itself also prepares lineups.
- No retroactive application insertion for already passed dates: after an outage the job resumes the current game date, processing future eligible races. Unprocessed historical deadlines require audit. It respects both pause flags, backs off for 10 real minutes after caught failures, and avoids launching near a stage's scheduled start. The race runtime runs independently. SQL statement and lock timeouts also bound the cron job.
- Original procedure bodies are guarded by exact source hashes. Existing function permissions are preserved; new worker/state denied to anon/authenticated/PUBLIC. No compute upgrade.

## Private regression
Run in an empty directory with Node.js available:
```sh
npm install --no-audit --no-fund @electric-sql/pglite@0.3.15
node test.mjs
```
The harness uses embedded PostgreSQL (not a production clone); original caller and allocation function bodies are real and hashed; dependent gameplay routines and pg_cron are test doubles. 13 checks passed on 29 Dec 2026, including 60 repeated scheduler checks triggering zero heavy allocation calls. This proves SQL compilation and fixture-level control flow, not actual workload throughput, real multi-session lock behavior, complete gameplay integration, or pg_cron delivery.

## Controlled installation
Use install.sql against an approved isolated current-schema copy, check actual game clock progress, real cron runs, human application decision windows, lineups, race stage completion and timing. After explicit production authorization, apply in a quiet window. The transaction fails closed on changed routine bodies or conflicting cron name. Observe worker state and cron.job_run_details, hourly game processor timings, error rates and game time. Investigate continued timeouts/restarts separately.
```sql
SELECT * FROM private.ppm_youth_allocation_worker_state_v1;
SELECT j.jobname,r.status,r.start_time,r.end_time,r.return_message
FROM cron.job j JOIN cron.job_run_details r USING(jobid)
WHERE j.jobname='ppm-youth-allocation-worker-v1' ORDER BY r.start_time DESC LIMIT 20;
```
Rollback: rollback.sql removes only the named new job and worker/state, restores exact original caller definitions and checks for drift and worker overlap before mutation. Run it only with approval; it does not delete race data or undo legitimate completed allocations.
