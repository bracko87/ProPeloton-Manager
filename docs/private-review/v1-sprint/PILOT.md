# Version I replay review

The four production entry points in the repository remain unchanged. The review builds a separate candidate and a rollback copy locally. There is no activation command. Keep live scoring on the current workers while unresolved strict replay failures are investigated.

## Reproduce

Use the review commit in a clean detached test worktree with Node 24, Git history for the pinned sources, and the original private V1-Multi folder outside Git. From the repository root in Windows CMD run the short check or the complete check.

```bat
docs\private-review\v1-sprint\run-pilot.cmd
docs\private-review\v1-sprint\run-pilot.cmd "C:\PrivateRaceTests\V1-Multi" full
```

The short check exercises the worker calculation on two mountain inputs, then compares fixture 04 seeds 6, 8, 68 and fixture 12 seed 0. The full check covers 20 stages with seeds 0 through 99. Seed 0 keeps the saved deterministic seed. Interrupted runs resume from a separate cache. If an original Version I result is absent, the check rebuilds it under a separate original directory. Existing result files are preserved.

The command creates a new disabled-pilot folder under the private data directory. Review the manifest and the printed summary. Keep inputs, generated engines, and race outputs out of Git. The summary JSON under the printed line folder contains stage keys and seed numbers. A passing comparison establishes that no previously passing replay failed and that the recorded sporting outputs matched. Check step9Failures separately for unresolved issues.

## Replay changes

- At the line, describe a confirmed front-to-peloton catch before the winner checkpoint. Exclude riders already named in a same-line catch and use the authoritative finishing groups. Preserve mixed transitions.
- At final replay assembly, check for a single dropped rider who briefly appears at a synthetic bridge contact and merge, then is immediately back in a dropped group. Require a recorded terrain loss and uninterrupted separation up to the contact. Preserve real transitions, incidents, scoring events and the final classification. Reindex remaining checkpoints. The rejected attempt to remove bridges before incidents is excluded.
- The worker tests replay the reviewed calculation logic through synchronization and post-stage acceptance using local inputs and simulated service calls. They check full finish resolution, road resolution and intermediate point finalization on two mountain fixtures. They do not execute queue leases, HTTP requests, database writes, result submission or publication.

## One-stage scope

Only Trofeo Andratx - Pollensa stage 1 can call the proposed routing function. Its scheduled start is 2000-02-01 12:30 in game time. The read-only pilot-preflight.sql checks identity, schedule, history, existing pilot exclusions, automation, quarantine, scenario reservations and recovery state. Repeat it against the current database before considering a release.

The disabled SQL is a draft for separate database testing. It creates an empty approval table, a service-only routing function, and a submission guard scoped to the target. It leaves the existing mountain approval and claim logic intact. Without an approval, the routing function returns the original route. All other stages skip the new lookup. The generated worker package sends an approved run through the checkpointed path, binds specialties on the first step, and validates the stage, automation owner, run, engine revision, and roster on recovery. It refuses to publish a degraded pilot replay.

Before any rollout, verify staging SQL, Edge bundling and resource use, service authorization, all worker source hashes, and the original authentication configuration. Never use a stale rollback bundle if production has changed. Check an untouched stage, a retry, an old checkpoint, a competing claim and a rejected submission in isolation. No real stage should be claimed for these checks.

## Reversibility

Until deployment, no rollback is necessary. For a future pre-claim rollback, pilot-disarm.sql refuses a stage with claim history. Keep the routing function available while pilot-aware workers remain deployed. Compare rollback files against production before restoring workers. After a claim, keep the exact pinned code available and investigate any failure. Do not remove a binding, reset a lease, rerun a race or override an official result. The read-only pilot-status.sql is for use after a disabled installation.

## Offline comparison with Version I

The complete matched rerun covered 20 saved stages and 100 seeds each. It used the Version I benchmark inputs identified by revision d25ced3562b6 and the revised checkpointed engine with SHA-256 a4df2652bd0e2f9b39cf50ae0c0d80febc7f5df1905c4e244d63c7d13396d8eb.

| Check | Version I | Revised |
| --- | ---: | ---: |
| Raw replay failures | 175 | 140 |
| Failures after step 9 normalization | 124 | 118 |
| Coffee Highlands stage 4 failures after step 9 | 6 | 4 |
| Mountain stages with flat finishes failing after step 9 | 89 of 500 | 86 of 500 |

No previously passing run failed either check. No rider rank or gap changed. The six cases fixed after normalization were fixture 04 seeds 6, 8 and 68, fixture 12 seeds 0 and 62, and fixture 14 seed 27. The separate worker harness confirmed exact road, finish and intermediate point finalization equality for fixtures 11 and 12 on their saved seeds. This harness stops before output submission. The live preflight was read-only. No SQL installation, deployment or stage claim was performed.

The largest remaining cluster is the Red Sea Highlands Classic, with 57 failures out of 100. In 53 cases the replay reports an unsupported front-group transfer and a breakaway membership change. Investigate these transitions before approving live scoring. Keep the existing validators in place.
