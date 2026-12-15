# Registration v2 — release review (15 December 2026)

Status: verified candidate; draft PR #330; **no production installation, rollout activation, merge, or Netlify deployment authorized**.

## Verified evidence

| Check | Evidence |
| --- | --- |
| Complete production schema-only restore and atomic installation of all eight SQL candidates, rollout OFF and rollback | [49569392573](https://github.com/bracko87/ProPeloton-Manager/actions/runs/49569392573), head 78bf8ebdf3895e8861233924b169a18b56bfc276 |
| Notification preference seed | Only two non-user reference rows in rehearsal transaction; real FK regression passed |
| Actual official SQL hidden submission/publication | [49572077295](https://github.com/bracko87/ProPeloton-Manager/actions/runs/49572077295), 20 assertions |
| Deployed direct worker and fallback compatibility, actual core publication using deployed direct output | [49572316822](https://github.com/bracko87/ProPeloton-Manager/actions/runs/49572316822), 12 worker assertions plus 20 publication assertions; previous policy, localization, selection, financial, scheduler, and offline simulation tests pass |
| Live function fingerprint check | 27/27 read-only matches: 24 runtime candidate baseline guards plus 3 unchanged official writer functions |
| Runtime candidate identity | All eight SQL file blobs identical between full-schema successful head 78bf8eb and tested head e77117d |
| Draft PR | Mergeable as checked at e77117db8160d4ad4713cb494ab385f532ab4ec1 |

The actual deployed Supabase Edge runner was retrieved read-only: universal-race-stage-runner version 56, direct source f86091cd650f33c1cacb8e62eb8953bafd4f9f27, primary adapter/output 878aa8ae0db95d97fa5385513d2c1394e3a791a2, fallback adapter/output 90fc6ce06197f4537b6088d30252b60025f39253. The fixture executes exact pinned pure worker code for an ordinary flat 120 km stage and emergency fallback; all five teams and ten riders match the SQL-finalized sporting identities, including the developing squad. The unchanged actual submit/finalize SQL writes hidden calculation, enforces reveal/replay gates, publishes ten run-scoped result and rider-state rows and one official authority, rolls back an injected downstream failure, rejects conflicts, and handles duplicate publication. Separate downstream effect functions (fatigue, health, supplies, wear, cumulative classifications, international points, prizes) are instrumented stubs here, not full actual downstream calculations. No real worker HTTP invocation, actual production publication, or full-schema populated lifecycle run has been performed.

The deployed direct worker is newer than the worker file present at the feature branch baseline. Do not redeploy any Edge worker from this branch or roll back the unrelated POL-010 worker release. The PR contains no Edge worker source modifications.

## Remaining release conditions and sequencing

1. Remove temporary REGV2_SCHEMA_READY repository variable and the 86 protected schema archive parts plus checksum from the dedicated GitHub environment using stage-schema-transfer.ps1 -Cleanup. Verify absence by listing names only. Do not remove unrelated secrets. The successful hosted test already removed its disposable container and runner files. No further schema archive is needed for the eight unchanged SQL candidates; if runtime SQL changes later, a fresh approved rehearsal may be required.
2. Before any release, confirm current main and live fingerprints again, current game date/transition counts, and that no live simulation or finalization is disrupted. Review global lifecycle RPC grants against authorized callers (repository searches alone do not prove absence of external callers), guest/direct-write paths, calendar/season rescheduling and existing notification wording. These are not established by schema installation or the synthetic stage alone. No automatic release on workflow success.
3. Obtain separate owner approval for production database installation, frontend release, and eventual activation. Combine the exact eight reviewed SQL files in the tested order in a single transaction with rollout OFF, with baseline guards and pre/post checks. The rehearsal-only reference seed is NOT a production migration; production already has the two catalog parents. Candidates remain outside supabase/migrations intentionally. Do not apply partial files one by one. Do not use any test fixture, schema export, or modified worker in production.
4. Verify disabled behavior and existing registration flows, then owner-approved frontend deployment through the normal manual Netlify release procedure. Only after compatibility is confirmed, obtain explicit approval to activate the rollout and record the precise protected/grandfathered race transition snapshot. Activation must be separate from installation; disabling stops new opt-ins, does not undo already marked races. Do not use blanket reversal of activated races. Preserve original accepted and closed entries and existing official results.
5. Verify the first eligible opted-in race and finalization through live health/read-only evidence, and handle any failure using the existing recovery paths; stop new opt-ins if necessary with separate authorized incident handling. Do not create test clubs, fake official results, or modify existing user data in production for testing.

No deployment, merge or production write occurred while preparing this review.
