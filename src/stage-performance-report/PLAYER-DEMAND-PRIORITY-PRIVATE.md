# Player-demand stage report priority — private hold

This is a review-only SQL candidate. It is not a migration, is not wired to CI deployment, and must not be applied to the live database without separate guarded approval. The existing localhost worker points at the PPM database, so merely switching branches cannot exercise the new database admission policy.

- Keeps the existing global SQL lane, hard background_allowed() race/publication safeguards, restart/buffer/cooldown checks and global single-report lease.
- Pilot-only priority for small (at most 1 MiB stored size, not a memory guarantee) completed snapshots where only explicitly named telemetry/advisory work is waiting. Unknown, critical or older-than-ten-minute work blocks. No scheduler or race source changes.
- Idle report lane can admit the next eligible request five seconds after completion. Priority over optional work retains a two-minute report cooldown to leave capacity for other work. Critical capacity is rechecked at evidence and finish. Deferrals are not failures and retry after 30 seconds; existing evidence errors retain five-minute backoff.
- Existing premium/free access, confirmed debit, publication eligibility, expiry, ownership checks and grants are unchanged.
- Local client uses existing visible-page retry and one-computation loopback worker. No hosted deployment.

## Verified privately
PGlite 0.6.4, Node 24: `priority-integration.mjs` and `click-integration.mjs` passed. Existing `scripts/stage-report-local-worker.test.mjs` and `visibleQueueRetry.test.mjs` passed five tests including 1/5/10/25 simultaneous clicks. This is a fixture test with a simulated scheduler; no production load or Windows localhost test has been performed.

## Reproduce
From repository root, install project dependencies and temporary PGlite 0.6.4 without changing the lockfile. Run:
```
npm install --no-save --package-lock=false @electric-sql/pglite@0.6.4
node src/stage-performance-report/priority-integration.mjs
node src/stage-performance-report/click-integration.mjs
node --test scripts/stage-report-local-worker.test.mjs src/stage-performance-report/visibleQueueRetry.test.mjs
```
Before any live activation, confirm current function checksums, rollout stays restricted to the approved pilot, scheduler health and no active lease. The SQL has fail-closed guards and short lock/statement timeouts. Do not retry an installation error blindly. No separate database or paid infrastructure is required for fixture tests.
