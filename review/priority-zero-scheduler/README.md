# Priority 0 – scheduler V2 review only
Do not merge or deploy. This is a standalone candidate derived from the Scheduler V1 SQL review archive, not a production migration. No live data, credentials or application source are included.

## Implemented
Persistent singleton queue and gate; nonblocking claim; token + epoch + job fencing; atomic monotonic checkpoint and outcome; maximum 256 KiB scheduler metadata; durable cooldown starts on first separate committed observation of release (60 seconds normal / 120 seconds failure); separate supervisor role and audited expiry recovery; failure backoff and quarantine after 3 consecutive failures. Expiry never automatically grants a new lease. Recovery evidence is supplied by a trusted supervisor; its authenticity must be verified by the integration, not by the SQL itself.

## Validation
Embedded PostgreSQL 19 / PGlite 0.6.4 PASS: SQL regression, 1,000 sequential duplicate claim attempts, role checks, synthetic 100 clock ticks/250 race frames/600 riders/34 batches, persistent database close/reopen and rollback. Fixture simulates elapsed time; not a native concurrency test or real race/development parity proof.
Native test uses separate backends, 40 simultaneous claimants, lock contention, immediate server stop/start, actual 60-second cooldown, expiry and rollback. Run only on a disposable native PostgreSQL cluster; CI target uses a free standard Linux runner, no secrets and no production connection.

## Integration remains blocked
Inventory every existing cron/Edge worker and disable old entry points atomically only after adapters are validated; all heavy work must claim the same gate. V2.9 needs a stable input snapshot and bounded mutation transaction without holding game-clock or table-wide locks. Preserve weekly settlement and per-rider exactly-once ledger keys. Race computations must freeze input only at the existing tactics lock, maintain engine revision/RNG state and frame order, include fences on all checkpoint/result mutations, and prove identical final results and replay hashes before activating. Existing completed results remain immutable. A standalone gate cannot protect any worker that bypasses it. Verify actual deadline throughput; a cooldown on every small batch may be too slow, so production batch sizes/cooldown and queue fairness require real load measurements. Never use an expired timer by itself as evidence an external worker has stopped. No arbitrarily early tactics snapshot or skipped settlement.

## Rollback
The supplied rollback removes only the disposable schema/roles; NOT a production cutover rollback. Production adapter/cron rollback must drain active work, preserve committed checkpoints and restore original entry points under a single guarded cutover. No production changes were made by this review.
