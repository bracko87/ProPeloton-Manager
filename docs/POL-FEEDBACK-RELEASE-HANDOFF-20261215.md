# ProPeloton Manager — POL feedback release handoff
Date: 15/12/2026. **Owner approved controlled release at 09:05 UTC; cutover still blocked until the current stage publishes and safety preflight passes.**

## Scope and evidence
- Candidate: `test/pol-feedback-combined-20261215`, verified code HEAD `18ce667ed2ff282af92c9e24dcf4ae63043aed4a`; record the exact approved HEAD before release. Main/rollback baseline inspected: `40ca4370b570896c79c5eb2b5fc8505c34de1cc2`.
- POL-005 persistent clock/footer; POL-010 crossing order in all seven engine lanes; safe-resume compression preservation; authoritative replay entitlement UI. No database migration or historical results update is included.
- Combined regression at `2914566895288e069430be6baba15b299e88ea5a`: https://github.com/bracko87/ProPeloton-Manager/actions/runs/49500785695. Original 551/559, candidate 555/563, same eight inherited failures, no newly failing test names. 7/7 lanes, 28/28 selectors, 4/4 complete mocked worker submissions, 14/14 React DOM replay scenarios. Build passed.
- Final combined rerun on candidate `18ce667ed2ff282af92c9e24dcf4ae63043aed4a` completed successfully: https://github.com/bracko87/ProPeloton-Manager/actions/runs/49503033874 (all four jobs passed; 555/563 vs 551/559, identical eight pre-existing failures; no new failures). Main has not moved; candidate is 43 commits ahead, 0 behind. The inherited failures cover two replay/UI acceptance checks, two incident cases, two protect-leader rescue cases, opening attack energy and bridge pacing. They are not certified resolved.
- Deno 2.9.9: https://github.com/bracko87/ProPeloton-Manager/actions/runs/49502475044. 5/5 synthetic race scenarios including incident-enabled and sharded checkpoint recovery. Peak standalone process RSS 396 MiB, heap 94 MiB; these are not hosted per-isolate limits.
- Self-hosted Edge resource gate PASSED: https://github.com/bracko87/ProPeloton-Manager/actions/runs/49503033828 at candidate commit `18ce667ed2ff282af92c9e24dcf4ae63043aed4a`. Supabase Edge Runtime v1.74.0 pinned image digest `sha256:2781daf92394db91f7e94129cc3d04ec474ad16a8fe64b3fbeef6e7d557ab120`; fresh isolates with 256 MB memory and 2 s CPU limits, 44 successful invocations over four synthetic races (72 baseline with shards, 96 baseline, 72 mountain with shards, 72 breakaway with shards), all incidents enabled. Maximum observed checkpoint response 11,513,364 bytes; largest measured pre-submission worker elapsed wall time 890 ms. No resource-limit failure. This is self-hosted with mocked database persistence, not hosted service verification; actual hosted RPC/lease/persistence, encrypted claim handling, direct/pass2 full lifecycle and signed-in UI playback remain unverified.
- No separate staging project or Supabase preview branch was available on inspection. Creating one could incur cost and must not be done without approval; use synthetic data, not a production copy.

## Rollback source (verified read-only)
Live entrypoint source text matches main baseline (line endings normalized) on 15/12/2026:

| Slug | Live version | Baseline blob SHA | Hosted bundle SHA-256 |
|---|---:|---|---|
| universal-race-stage-safe-resume | 82 | 9e277555393e7f9ffd1376c46eef8df2e96a605f | 1805c624535257a91c7a77b9cc012b554fe4e0922b4b5bb355f0d42b7c872894 |
| universal-race-stage-runner | 54 | 9d18632d6570b3081fa9bb0db94b6bdd1d1d7167 | 82beab4bbb81737ed645c69085fbaa14a286deeb8e4db80d213d170319de15a9 |
| universal-race-stage-pass2-resume | 72 | a9c66cb6c515a7b16cde054559c87d95d3db5497 | c475085da710e422c6c3d8be09754ea1bc0efdd6fed441b2cd0b58a44594c084 |

All three existing functions have gateway JWT verification disabled and perform their own authorization; preserve existing authorization/config, do not expose secrets. Runner also has an empty import map (`{"imports":{}}`). No production credentials are included here. Before release, download fresh exact sources/settings and record previous successful Netlify deployment ID. The live versions may change; a mismatch is a STOP gate requiring a new comparison.

## Preflight — read-only
Re-run immediately before approval and again immediately before switching workers. The prior check found Aotearoa Cycling Classic stage 2 calculated_hidden, running simulation with complete output snapshot. Game clock at 09:05 UTC was 11/01/2000 05:58; scheduled stage start 08:00 game time. There were zero active safe jobs and zero active safe leases, but one running simulation. Do not recalculate or edit that stage. Wait for normal publication and a quiet interval.

```sql
select now() as checked_at, public.get_current_game_timestamp() as game_clock;
select status, count(*) from public.race_stage_safe_calculation_v1 group by status;
select r.name, rs.stage_number, run.status, s.last_status,
       (run.result_summary_json ? 'output_snapshot') as calculated_output
from public.race_stage_simulation_runs run
join public.races r on r.id=run.race_id
join public.race_stages rs on rs.id=run.stage_id
left join public.race_stage_automation_state s on s.stage_id=run.stage_id
where run.status='running';
select last_status, count(*) from public.race_stage_automation_state group by last_status;
select jobid,jobname,schedule,active from cron.job
where jobname ilike '%race%' order by jobname;
select active_engine,typescript_execution_enabled,typescript_lifecycle_enabled,
       legacy_execution_enabled,typescript_calculation_lead_hours,
       typescript_replay_duration_real_seconds
from public.race_engine_runtime_control_v1 where singleton_id;
```

STOP if any pending/running safe job, unfinished direct/pass2 job, active lease, live replay, pending result publication, or imminent calculation. Check current due-stage horizon (production calculation lead 5 game hours) and scheduler triggers. Several worker/guard cron jobs run every minute, so a one-time empty queue check alone is not a mutual-exclusion guarantee. Obtain an explicitly approved coordinated claim freeze or a verified quiet maintenance window before deploying any worker. Do not change runtime flags or cron settings merely on the basis of this document. The general new-calculation claim checks execution/lifecycle flags but the safe-resume claim does not; a blanket execution flag is not a proven freeze of every path. Preserve publication/recovery, record all pre-release states, and avoid disabling unrelated jobs.

## Coordinated release procedure — not executed
1. Confirm all required CI gates, review the eight inherited test failures, and either pass a hosted staging acceptance test or obtain a documented owner decision to accept the residual risk with a staged production smoke check. Verify the approved exact candidate commit and no main drift.
2. Confirm Netlify automatic builds are locked/paused or otherwise independently controlled before any main merge. Existing Netlify workflow is linked to main; actual auto-build setting was not inspected. Record the previous published deploy.
3. Main has an automatic push-triggered single-safe-resume deployment workflow. The candidate changes it to manual main-only dispatch with explicit confirmation; verify that guard is present and effective before merging. Do not dispatch the legacy single-worker workflow for this three-worker release. Do not merge while production is on hold.
4. Confirm no active work and enforce the approved admission freeze/maintenance window. Preserve existing job rows, source pins, result snapshots, and authorization. Record live worker versions and read-only state again.
5. Under explicit approval, use the reviewed exact commit to deploy the three named worker functions in a coordinated window. Verify each deployed source and configuration before lifting the freeze. Never run a broad deploy of all functions or a database schema push. New and historical pins are not interchangeable. Do not allow direct worker jobs to span the cutover.
6. Verify a new real stage from its normal scheduler lifecycle: correct pinned engine, calculation through hidden output, replay at the game start, correct physical crossing order, conserved awards, official ledger matches replay, no duplicate publication, no resource-limit errors or retry loop. Test a non-Premium participant's own replay and unrelated race access without purchasing anything. If frontend deployment is needed for UI testing, use the approved Netlify deployment and verify exact commit and status.
7. Deploy frontend only via the owner-approved Netlify procedure, exactly once. Confirm persistent footer at desktop/mobile scroll bottom, replay access, and normal existing game functionality.
8. Compare pre/post official stage counts and state; monitor subsequent flat and mountain race lifecycle. Keep historical Guanacaste Stage 2 unchanged unless separately approved.

## Abort/rollback
- Stop on source/config mismatch, unexpected main change, active/in-flight work, any new regression, resource error, lost official/replay alignment, duplicate publication, wrong entitlement, or incomplete deployment.
- Keep scheduling freeze until all three workers are consistent. If no candidate jobs started, restore exact baseline function sources/settings recorded above; verify all three actual versions/source hashes. Restore only the previous Netlify deployment if frontend was released. Avoid destructive database rollback.
- If a candidate checkpoint already exists, old workers may not recognize the new pins. Do NOT downgrade them while such jobs are active. Preserve the checkpoint, drain or explicitly recover under the candidate-compatible worker, then restore baseline only after an approved plan. If results have been published, do not delete/recalculate them as a rollback mechanism.
- Release only after worker consistency, restored scheduler states, and correct lifecycle have been verified.

## Release decision and remaining gates
- Owner approved proceeding with recommended controlled production release after the current race, without purchasing staging; hosted persistence and signed-in UI remain unverified until release smoke checks.
- At 09:05 UTC, Aotearoa stage 2 remains calculated_hidden; no live deployment was executed. Recheck publication and safety gates before changing workers. Next scheduled race: Rio Summer Classic on 11/01/2000 16:15 game time, nominal calculation due 11:15 with current five-game-hour lead. No claim freeze, cron change, main merge, or Netlify publish has been executed.
- Historical correction is not part of this release.

## 09:15 UTC owner override — manual Netlify publication
The owner reserves the final Netlify deployment/publication for himself. This overrides any earlier authorization or runbook instruction to publish or trigger a frontend deployment automatically. The 11:25 Europe/Berlin automation is updated to Supabase and GitHub only. The exact candidate includes the approved footer scroll transition and clock as well as replay entitlement and all scoring/publication changes. Do not trigger a Netlify API build, hook or deployment workflow. If Netlify auto-publication is not provably locked/disabled, do not merge main; ask the owner to lock the currently published deploy. A locked site's normal Git-linked build may prepare an unpublished candidate after the approved merge, but do not publish it. The owner selects the successful exact-commit deploy and clicks Publish deploy only after the backend/GitHub readiness report. If builds are stopped entirely, the owner can initiate a build manually once readiness is confirmed, keeping auto-publishing locked. The read-only Netlify check and exact production build command verification are in https://github.com/bracko87/ProPeloton-Manager/actions/runs/49505877499 ; inspect final results and recheck the actual lock before main merge. The static CI artifact is for inspection only, not a substitute for the linked Netlify build with its functions, environment and configuration.

Manual handoff validation result at 09:16 UTC: exact Netlify production build command and production flags PASSED, including static page checks and archive upload. Read-only Netlify API inspection FAILED because the GitHub runner has no NETLIFY_AUTH_TOKEN on this branch. No API request or deployment occurred. Owner must verify Lock to stop auto publishing (or already locked) in the Netlify dashboard before the task can safely merge main; do not treat absent credentials as evidence of a lock. Record the owner's confirmation/screenshot and current published deploy if available. If publishing lock cannot be established, leave main untouched.


## Production cutover record — 15/12/2026, approximately 11:38 CET
- Owner screenshot confirms Netlify publishing locked (button reads "Unlock to start auto publishing"); previous published frontend main@d871958, Netlify Drop. Do not unlock or publish automatically.
- Read-only live checks showed Aotearoa stage 2 published, zero running simulations, recoverable failed calculations, ready due stages, reserved scenarios, pending safe jobs and outstanding publications. Next scheduled calculation 11/01/2000 11:15 game time. Verified quiet window at each step (game clock 09:02–09:04), no scheduler/cron changes or admission freeze used.
- All three original live source files matched baseline. Deployed exact candidate 18ce667ed2ff282af92c9e24dcf4ae63043aed4a, preserved existing JWT/config and supporting files. Re-read all deployed sources after each deployment and verified exact candidate text and ACTIVE status.

| Worker | New version | Hosted bundle SHA-256 |
|---|---:|---|
| safe-resume | 83 | 46e0ec33ff4122aaf3bd7ac75ef95b2be55a7adb94c209570077480da7df7daa |
| stage-runner | 55 | b334f41fca9c82c2ff7adee00389b9161e6714f1caafb0d93cd7425e71224a6b |
| pass2-resume | 73 | afd469e742c8b9cc006f90e9975cf4d75f59c8ed9bad57b95a53012b5ce83dd2 |

- Opened PR #332 https://github.com/bracko87/ProPeloton-Manager/pull/332 for exact candidate and unchanged baseline. Await final PR validation/merge. Netlify is owner-manual only. Hosted next-stage execution and signed-in UI playback remain outstanding; do not claim these passed yet.

## GitHub integration and manual frontend handoff
- PR #332 merged into main at `7b58e00fa991000888888e832558b72bec4be843`; compared Git trees: main and approved candidate exactly identical, tree `694e0dee82375b0b32aed29a4566a4c21acecde6`. Seven PR workflows passed; eighth completed all mandatory build, pin, physics and targeted regression steps before the non-blocking full legacy suite. Existing combined regression compared identical eight failures. Post-merge CI is validation only as observed, and no deployment workflow was triggered by us.
- Reverified active Supabase worker versions 83/55/73 and zero running calculations, active safe jobs, or outstanding publications after merge. No production data/result edits. Hosted next-stage execution still must be observed; no signed-in UI playback verification yet.
- Exact production-configured static build available in workflow https://github.com/bracko87/ProPeloton-Manager/actions/runs/49505877499 (artifact `pol-18ce667-netlify-static-inspection`, ID 16861454077, checkout exact approved candidate, Netlify build command and production flags, static checks passed). Read-only Netlify access job failed for missing credential; owner screenshot independently confirmed locked publishing. Owner can use the normal manual Netlify procedure with main or this static build for his existing Drop workflow. Do not unlock automatic publishing, initiate build hooks, or publish on his behalf.
