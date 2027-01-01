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

## Second review — integrated read path and actual race verification
The new `sql/compact-sections-review.sql` is a separate, guarded SQL review **after** the pricing script. It adds one private indexed table, with no grants to clients or service role, and a private owner-only adoption helper. The existing paid/unpaid readers perform a single lookup only when a lightweight report is actually opened, after ownership, authoritative participation, current entitlement and coin checks. Results and incidents are unchanged and recorded recovery estimates are added to the existing recovery rows. Existing full reports remain untouched. No new public RPC, scheduler, heavy replay read, race writer or mandatory producer change. Imports require an already requested stage, official run and exact roster, one report lock, capacity, no active lease and five-second cooldown; bounded expiry reclamation (five rows maximum) happens only on admitted import. Stored supplement expires seven game days after publication.

**Current limit:** For past stages without existing detailed data, prepare a compact supplement from an authorized local database copy or a verified existing official report export. This is a private pilot input, not a fully automatic historical recovery mechanism. No live snapshot scan or bulk backfill. Future automatic publisher-side capture remains disabled pending representative local race-output benchmarking, in coordination with stabilization.

Local/offline workflow:
1. Install the two review SQL scripts in an isolated database copy, or only after separate guarded LECO pilot activation approval in the hosted database used by localhost. The code merge does not activate either script.
2. Open/request the stage in the actual game and let the existing lightweight worker complete. If an official detailed report already exists, no import is necessary.
3. For an eligible stage whose full recorded evidence is available on an authorized LOCAL database copy, export ONE stage using `sql/export-compact-source-local-only.sql` (psql variable stage_id, -qAt). Never run this export against the hosted project. Alternatively use an existing verified detailed report JSON export plus its independently verified official run UUID.
4. `node src/stage-performance-report/prepare-compact-report-sql.mjs "<local-export.json>" [official-run-uuid] > compact-import.sql`. This offline command emits a narrowly scoped, parameter-safe SQL transaction, without connecting to any database.
5. The trusted database operator can run the generated SQL in the approved pilot database. If adopted is false, don't bypass the guard: check expiry, request status, correct run/roster and capacity/cooldown. Reopen the report in localhost. No new fee for existing unlocks.
6. Existing Windows localhost start remains `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\start-stage-report-local.ps1 -Lightweight`. No keys are committed or sent in chat.

Actual read-only verification (January 1 client session): Figueira Champs official run, six LECO riders, 24 tactical assessments, six recovery estimates (2,2,2,2,1,2), one resource row. Saved export JSON canonical MD5 matched the live cached report exactly (74e854b7031c0a276fb35af223aa3cba). The official snapshot's stored size was 2,789,166 bytes; no full snapshot was fetched. Tour de Provence previously cached report had no phase or resource evidence in its lightweight payload. No production writes, job changes or deployment.
Run `node src/stage-performance-report/compact-sections-integration.mjs` for the integrated fixtures. For the independently matched actual Figueira export, set PPM_REAL_REPORT_FIXTURE to its local filename and repeat. No real report data is committed. 
