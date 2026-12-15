# TRN-001 / TRN-002 review and release gate

Status: review candidate; no production writes. This branch is separate from the manual and race-engine work.

## Decisions requiring review

- Recovery intensity overrides any non-Day Off focus at activity consumption, normalizing to the existing Recovery focus + Normal intensity path (zero fatigue load, zero development, recovery bonus 2). Day Off is unchanged. This applies to the manual/default and coach/daily-override paths. The original chosen plan is not rewritten.
- Endurance, Resistance, Race IQ and Teamwork each allocate 40% of earned progress to the chosen skill and distribute the remaining 60% among related skills. Each new distribution sums to 100%; the five existing General/Sprint/Climbing/Flat/Time Trial distributions are unchanged. These are proposed balance choices, not an existing approved design.
- Forward-only. Do not recalculate already processed historical activities or modify rider skills, progress banks or plans. Unsettled earned progress from affected sessions needs separate review if retrospective correction is desired.

## Verification

The fixture contains only the reviewed production function definitions, no player records. The regression runs actual PL/pgSQL decision blocks extracted from both installed daily functions and calls the real focus allocation function with an isolated progress sink. This is a logic-level test, not a full race/training integration test.

Local run in a disposable empty PostgreSQL 17 database: `psql -v ON_ERROR_STOP=1 -f scripts/training-regression/regression.sql`.

## Before release

1. Review the four new allocation distributions and verify the isolated regression result.
2. Test full daily processing in an isolated representative game database: manual/default, persistent override, coach and one-day override; medical/race/camp skip rules; repeat processing and weekly settlement. Confirm Recovery requests produce correct daily activity and net fatigue results, with no skill gain.
3. Generate a dated migration with Supabase CLI and incorporate the reviewed guarded SQL from `supabase/patches/trn-001-002.sql`. The patch is not yet a registered migration because the CLI is unavailable in the authoring environment. Verify fingerprints against the target database; if drift is detected, stop and re-review the new definitions.
4. Review existing function execute privileges separately. This patch preserves existing identities and ACLs; it grants no new access.
5. Obtain release approval. Apply only the reviewed database migration, verify definitions and real activity records, then update the manual and translations to match actual behavior. No frontend or race-engine deploy is included here.

## Follow-up verification (15 December 2026)

- Live daily fatigue processor also contained a legacy participation fallback that assigned 12 workload points to explicit zero-load regular recovery activities. Two current-season recovery activities satisfy that condition. The guarded patch now additionally excludes regular-training recovery activities from that fallback, preserving the existing legacy behavior for every other source/type and positive load.
- An unused legacy focus-distribution helper already contains different weights (55% target for the four specialist focuses). No stored-function callers were identified in the live catalog. The reviewed proposal continues to use the 40% target from the preceding design review, matching existing active Sprint/Climbing progression. Do not treat the unused helper as the effective progression distribution.
- Added `integration.sql`: actual daily manual/coach processing, actual fatigue settlement, four live training effect triggers, actual weekly settlement, headroom and progress-bank functions, run against a synthetic schema/roster with deterministic peripheral effect stubs. This does not constitute a complete clone of production or a full UI test.
- No production writes, no historical reprocessing. Sessions in an unprocessed week will naturally use the new distribution at the next settlement; already-settled weeks are not replayed.

## Release candidate prepared

The Supabase CLI generated the migration name in an unlinked temporary runner. The versioned migration `supabase/migrations/20261215092658_trn_001_002_training_recovery_specialist_focus_v1.sql` is byte-for-byte identical to the tested patch. The guarded rollback at `supabase/patches/trn-001-002-rollback.sql` restores all four original function fingerprints and was verified together with reapplication. Successful workflow: https://github.com/bracko87/ProPeloton-Manager/actions/runs/49507699364 . Production still has all four original reviewed fingerprints. No migration has been applied to any hosted database. Do not apply until explicitly approved and all concurrent release work has been reconciled. The English manual on the separate documentation branch has staged corrected behavior, which must not ship before the gameplay release.
