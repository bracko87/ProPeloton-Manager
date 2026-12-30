# Dubai S4 — successful supervised submission, 30 December 2026

Production stage 86043887-0e85-4f47-b017-2fce99b2ce5f, original run 023816b2-55d0-40d8-9461-d32116b3f66a, Version I revision fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f. Scope explicitly authorized by user. No general engine deployment.

## Isolated benchmarks

Actual retained output, native PostgreSQL 17.6 fixture; database RSS sampled every 10 ms. Shared buffers 32 MB, work_mem 4 MB, max connections 10; production has other workload and 512 MB shared buffers, so these are comparative fixture measurements, not live memory readings.

| Method | Peak sampled backend RSS KiB | Outcome |
|---|---:|---|
| Original single chunk assembly and submit | 1,656,444 | Valid hidden receipt; excessive memory |
| Naive aggregate all frame shards and submit | 1,950,260 | Valid hidden receipt; worse memory |
| Separate parse and original submit | 1,030,260 | Valid hidden receipt |
| Separate parse and original submit with full sporting-point and Version I provenance trigger source | 1,130,768 | Valid hidden receipt |
| Incremental ten-frame JSONB append, prebuilt output and prebuilt summary, original submission checks with production point/provenance triggers | 658,844 | Valid hidden receipt |

Last method: final append peak 583,796 KiB; build exact output 615,652; canonical hash 330,744; build summary 658,844; submit prebuilt summary 457,944; verify persisted result 476,892. Approximately 60% reduction versus original monolithic submission. Fixture includes actual five point definitions, actual input/output, deployed point validation functions and triggers and Version I provenance trigger. Not the complete production schema.

## Production execution evidence

Private staging, restricted grants. Existing 249 matching checkpoint frames copied; other 51 frames taken from exact verified original transfer. All 300 frame digests checked before incremental append. Built output using original metadata and 30 bounded 10-frame batches. Exact canonical MD5 771c4a6f4ebfd3dc1809cd1372e2036d. Exact input hash 47b7215ff2553f5a05695b05754e26a9. Prebuilt summary output independently matched same canonical hash before commit.

Stage-specific private function derived from current deployed universal_race_stage_submit_calculation_v1: all original input/output identity, contract, manifest, status, idempotency and provenance checks preserved, normal production table triggers enabled; only the final summary allocation replaced with prebuilt verified summary, plus strict stage/run/hash guards. Scoped transaction acquired existing stage advisory lock, renewed only expired step-10 lease, submitted original snapshot, checked receipt, completed safe row without clearing original checkpoint (preservation requirement), inserted supervised_recovery/dubai_incremental_exact_output_submission audit. No sporting result modified, no fallback.

Actual production status immediately after transaction: calculated_hidden, error null, safe_status completed. Re-read persisted output hash equals 771c4a6f4ebfd3dc1809cd1372e2036d. Original checkpoint 59,015,940 bytes, MD5 986631386a48745c49c54d8c27880cbd; selected original lease still has all 99 chunks. DB postmaster start unchanged at 00:38:14 UTC, confirms no additional restart during recovery. Valencia officially published, completed, authority present, 162 results. Dubai official publication pending normal lifecycle at initial verification.

Private staging tables and scoped function remain until publication verification and retention review. No data from actual riders committed. General prevention still requires review, integration with worker, concurrency/retention guards, full-schema regression and explicit deployment approval. The previous database restart remains temporally associated with monolithic processing, not confirmed OOM.

## Final production publication and cleanup

Automatic publication reached replay_live but returned race_stage_publication_deferred_after_statement_timeout. After the real replay close and canonical reveal gates, called the unchanged public.universal_race_stage_finalize_v1 for this stage only with transaction-local statement_timeout 45s and lock_timeout 3s. Actual result status published: 164 official rider results, 164 rider states, 25 point results, 282 report events, 164 fatigue updates, supplies/equipment/health/classification/prize application completed, 10 prize payments totaling 47,500. No publication validation relaxed, no manual sporting output insertion. Re-read at 01:06:45 UTC (02:06:45 Germany): both stages published/completed, last_error null, original authority run IDs and matching output hashes, both Version I revision unchanged. DB postmaster start unchanged (00:38:14 UTC). Dubai original checkpoint still 59,015,940 bytes with exact original MD5; 504 original transfer chunk rows retained across all attempts; one supervised audit record. Discarded only the two temporary private staging tables and the stage-specific helper after publication-preservation guard passed. Original data was not deleted; no generic engine change deployed.

Next: implement a general bounded frame-batch submission path and durable receipt with memory/size budget, bounded retries, and publication-timeout regression tests; do not activate until reviewed and verified. Separate Valencia incident commentary fix remains candidate. Database restart cause not conclusively established.
