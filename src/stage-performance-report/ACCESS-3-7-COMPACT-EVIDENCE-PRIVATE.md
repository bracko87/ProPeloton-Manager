# Stage report policy and compact evidence — private review

Scope: LECO localhost pilot only. Never deploy or activate this SQL automatically.
No changes to stabilization, game clock, race simulation, scheduler, or global job lanes.

## Revised access
- Non-Premium: costs 3 coins per stage/one-day report, available from official publication until exactly 3 elapsed game days. Confirmation before requesting payment; debit only for successful access to an existing report. Stored purchase avoids repeat debit.
- Premium: free until exactly 7 elapsed game days. No purchase/plan overrides the current account's access deadline.
- Publication, ownership, official participation, and pilot gate still required.
- Existing report entries with longer storage deadlines cannot bypass the new access rule. New report/job/unlock records have a maximum 7-day storage deadline, separate from the current user's access deadline. This allows upgrades within the seven-day window without generating a second report. Old rows are not mass-updated or deleted.
- Only pending, explicitly requested jobs pass the lightweight generator. Current entitlement is rechecked even for older pending jobs. Existing report-only lock, capacity proxy and five-second real-time cooldown are unchanged. Use only the lightweight localhost mode for this pilot. No legacy/full-snapshot workers or scheduled generation should be enabled.
- SQL review replaces exactly four existing functions, with a LECO-only guard and exact normalized body checksums. If the live definitions differ, abort and verify rather than bypass the guard. No new tables, indexes, public permissions, or migration wiring.
- The checked-in schema fixtures are not a live database test. Validate real LECO permissions, coin-wallet behavior and content before any activation. No live balance changes during private testing.

## Restoring detailed evidence
A private pure projection and assembler prototype reuse the existing recorded-evidence extractor. Project from the already-resident authoritative result, never deserialize an old large replay from the DB, and retain only team-scoped recorded facts. The projection deliberately does not duplicate official results or incidents. It carries run/stage/team and participant identity, phase commands and evidence, equipment/nutrition modifiers and actual recovery estimates when present. Missing evidence remains missing. Maximum 16 riders, four phases per rider, bounded attempts/rows, and 64 KiB serialized size; reject oversized projections rather than silently make up data.

The fixture confirms the reconstructed detailed report equals the established full report, and contains no opponent/replay payload. It is not a real race benchmark. No production capture, storage table, backfill, or worker integration is included. Do not revive the heavy snapshot reader. The next private step is to benchmark extraction/sizing on representative real race evidence already available locally, then design a narrow, indexed, team/run-specific store with bounded short retention. Measure incremental publication overhead and read latency before considering enabling any capture; leave current lightweight mode operating. If capture is unsafe or historical evidence missing, retain the current reliable lightweight display. Avoid bulk backfills and bulk cleanup; any expiry reclamation should be bounded and separately verified.

## Private tests
Run in the existing PGlite review environment (requires @electric-sql/pglite):
- node src/stage-performance-report/access-policy-3-7-integration.mjs
- node --test src/stage-performance-report/compactTeamEvidence.test.mjs

Access fixtures exercise ownership, LECO gate, exact 3/7 game-day boundaries, free-tier confirmation/failed payment, one debit, repeat reads, upgrade, legacy read gate, delayed job expiry, capacity deferral, authoritative run, one-at-a-time/cooldown and unchanged stabilization gate. Compact fixtures check output equivalence, isolation, provenance mismatch, missing evidence and size cap.
