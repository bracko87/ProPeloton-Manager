# Version I step 10 recovery candidates — 30 December 2026

**Review only. No production changes, no merge, no deployment.** These files are deliberately isolated under experiments because GitHub main does not match deployed safe-resume version 97. No checkpoint, actual rider data, or transfer payload is committed.

## Valencia S5

Stage 44f46466-e7ed-4d9b-beba-b2e7b7aa4844, corrected Version I pin fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f. Exact private checkpoint verified 15,181,433 bytes, MD5 f2c78ce0a738e5106601b0dd7c96aac7. Database confirmed 90 matching frames and matching shard metadata after removal of the frame array. The deployed line.ts validator reproduced 13 bridge_progress_invalid errors, all lineage_membership_changed; phase7_replay_synchronized failed. A puncture separated a rider from F1; 13 later commentary entries retained the launch roster instead of the seven actual riders. The replay-only helper repairs commentary using authoritative prior incident proof plus current and preceding physical groups. No sporting logic, validation criteria, checkpoint, classification, or timing changes.

Actual checkpoint test: 13 -> 0 replay errors; Phase 7/8 and Phase 9 passed; hash of all non-commentary checkpoint content unchanged (SHA256 748238ea9b3cef166852f95458cbc1de207be88f25ead6119b5196f6da85443f). Idempotent. No incident evidence => original 13 errors and acceptance failure. Four synthetic tests passed.

The patch script targets the verified deployed index.ts SHA256 67d8753ba8aab501269351d3251dda891470a211f30df5632257effd23989357 and preserves source pins and validation. Copy the helper alongside a private deployment bundle; run patch-version97-worker.mjs on that bundle only. Node TypeScript strip and JS syntax check passed; not a full Deno deployment integration test.

## Dubai S4

Stage 86043887-0e85-4f47-b017-2fce99b2ce5f, same Version I pin. Four stale leases each retained 99 contiguous chunks totaling 57,921,558 bytes; no hidden-result receipt/hash in production run. Failure occurred in final submit RPC, not chunk upload. The original SQL aggregates the entire text, casts it to JSONB and persists the output in one transaction. Production HTTP 520 cause remains unconfirmed. 51 of 99 actual output chunks were checksum-verified; the connector then failed twice, so the complete production payload could not be tested.

The receipt candidate wraps the original SQL in a transaction, holds the lease row and stage advisory lock, validates the hidden-result contract, and writes a small receipt keyed by stage/run/lease. It never treats a missing receipt as success, never publishes, and refuses duplicate submission under a consumed lease. The optional worker patch --receipt requires SQL installation first. It checks a receipt once after a transport failure and does not upload again on the same invocation. This handles lost responses after commit, NOT a pre-commit resource/transport timeout.

PGlite isolated minimal schema and size-matched synthetic payload: 99 chunks, 57,921,558 bytes. Forced rollback left 99 chunks and no receipt; committed transfer returned a valid hidden receipt; injected lost response recovered exactly that receipt; consumed or incorrect leases cannot advance; no official publication. This does not reproduce the production 520 itself or measure Supabase Small memory use.

Step 10 failure guard candidate: known deterministic validation fails immediately into quarantine, third known submit transport failure quarantines, other steps retain prior behavior, stale lease and committed hidden results are protected, checkpoints and transfer chunks retained. Seven isolated PGlite tests passed. Watchdog integration and real load test remain required. Do not delete obsolete chunks until reviewed recovery/retention policy is approved.

## Run tests
- node --test reconcile-bridge-incident-commentary.test.mjs
- node test-valencia-checkpoint.mjs (authorized local private checkpoint and exact deployed core bundle required; see script; no data is committed).
- install the project's approved pinned @electric-sql/pglite version locally, then from this directory run node make-dubai-synthetic.mjs; SYNTHETIC=1 node test-dubai-receipt.mjs; node test-step10-guard.mjs.
- No production credentials required. Never run review SQL in production yet.

## Approval gate
Validate integration with actual worker bundle and full database schema in a local/staging environment, review privilege/lock ordering and watchdog behavior, then explicitly approve exact production change and supervised stage resume. No fallback or weakened Version I validation.
