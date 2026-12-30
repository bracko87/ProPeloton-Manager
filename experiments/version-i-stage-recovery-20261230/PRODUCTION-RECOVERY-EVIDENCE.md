# Supervised recovery evidence — 30 December 2026

Scope: user-approved recovery of the two specified stages, original Version I lane v1_terrain_i / pin fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f. No general deployment or validation bypass. This note supersedes the older partial Dubai evidence in README.

## Valencia S5

Stage 44f46466-e7ed-4d9b-beba-b2e7b7aa4844, run 12b60be5-8786-4973-a7e2-d8d64330bd0b. Scoped production transaction corrected only commentary riderIds/teamIds in 13 sharded replay frames (59,61,64,66,69,71,73,75,77,80,82,85,87), with original pin/run and raw checkpoint guard. Original raw checkpoint 15,181,433 bytes, MD5 f2c78ce0a738e5106601b0dd7c96aac7 unchanged when checked. Audited supervised_recovery/valencia_bridge_incident_commentary_only. Normal step 10 worker completed at 00:37:25 UTC with calculated_hidden receipt, input hash df5d3e5a3241fae107030702c73d8a37, output hash ed8ca22f1bfc296d715c925b5e6df361, application manifest ready. At game 13:20, automation reported replay_live and no error; official publication not yet observed. Sporting content untouched.

## Dubai S4

Stage 86043887-0e85-4f47-b017-2fce99b2ce5f, run 023816b2-55d0-40d8-9461-d32116b3f66a. Four stale leases each retained all 99 contiguous chunks. Exact lease 21e1cfe9-fdfd-4e63-977a-86b367f80e1d downloaded in bounded reads, every chunk MD5 verified, total 57,921,558 bytes; raw concatenated MD5 dc014b9b3bcc715ffd98e9dbe75f8cb3. Raw checkpoint 59,015,940 bytes, MD5 986631386a48745c49c54d8c27880cbd. Actual output 164 riders, 300 frames, synchronized replay, Phase 7/8 and 9 pass, manifest ready, persistence not yet applied. No production write or new attempt on Dubai. Original checkpoint and retained transfers preserved.

A read-only full payload assembly/parse timed out; database restart at 00:38:14 UTC confirmed by logs. This is temporal evidence, not proof of OOM or causality. Do not retry that monolithic query on production.

Actual-payload isolated PGlite fixture: original submit through candidate receipt wrapper returned calculated_hidden, 2939 ms; forced rollback preserved all 99 chunks; exact canonical output JSONB hash 771c4a6f4ebfd3dc1809cd1372e2036d and input hash 47b7215ff2553f5a05695b05754e26a9. Lost response after commit recovered identical receipt. No official publication.

Native PostgreSQL 17.6 fixture, original deployed SQL, shared_buffers 32MB, max_connections 10, work_mem 4MB, backend RSS sampled every 10 ms via /proc. Exact chunks, original SQL:
- baseline 36,212 KiB, peak 1,656,444 KiB (~1.58 GiB), 3963 ms, calculated_hidden, same input/output hashes.
- exact separate 300 JSONB frames plus metadata, jsonb_agg/jsonb_set then original submit: baseline 40,112 KiB, peak 1,950,260 KiB (~1.86 GiB), 4632 ms, identical hash and hidden receipt. Reject this naive sharded assembly as a memory optimization.
- production checkpoint shards versus exact output frame canonical digests: 249/300 identical, 51 differing (indices 27 through 77). Do not blindly substitute checkpoint frames.
- Native fixtures omit full production schema/triggers and concurrent traffic. RSS includes process shared pages; these figures are not production memory measurements and do not alone prove restart cause.

Production still failed, no authority or result rows at last status check. Safe next step: benchmark further memory-bounded persistence (not merely chunk upload), including all existing validation, replay and publication consumers, on full isolated schema. Require exact canonical output hash and full manifest/validation evidence, no sporting changes, and production resource headroom. Receipt and retry guard alone do not fix precommit pressure. No general SQL/worker deploy yet. Retain all original chunks and checkpoint until verified recovery and retention approval. No private payload or rider data is committed.
