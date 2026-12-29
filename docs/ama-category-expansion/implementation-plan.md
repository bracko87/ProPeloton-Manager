# AMA category and 200-race expansion

## Working branch
`feature/ama-category-200-race-expansion`

## Scope
- 200 additional annual calendar competitions.
- 70 existing hidden reserve race templates are included by creating scheduled calendar copies; do not expose or mutate the reserve templates themselves.
- 130 entirely new race concepts.
- Current format-based reserve proposal: 180 AMA competitions (50 reserve-derived + 130 new) and 20 professional reserve competitions (8 one-day ITT/TTT + 12 stage tours). See reserve-classification-proposal.md.
- AMA is visible to every player but application is restricted to Tier 4 teams.
- No new race dates January 1–5.
- Each AMA prize fund is individually assigned within $20,000–$50,000.
- AMA calendar must cover Europe, Asia, Africa, North America, South America and Oceania in every month.
- December race locations must have weekly average temperature 15–40°C. Avoid weeks with mean temperature below 5°C for all scheduled races; avoid snow-risk locations.
- 1–5 stages; real start/finish cities and route/elevation/checkpoint validation required.
- Do not deploy, publish, activate or modify production race records without separate approval.

## Verified database facts (read-only audit, 2026-12-27)
- `public.race_reserve_pool` contains 70 active, unpublished rows.
- Intended-use groups: 45 rows with national_championship, qualification, final and general_reserve; 17 rows additionally include national_association; 8 rows have national_association and general_reserve only.
- The reserve pool is explicitly a source-template registry. The migration `20261007115000_hidden_reserve_race_pool_v1.sql` documents that reserve races are standard race/stage records with no scheduled date and are cloned/assigned by national competitions and other special competitions.
- Therefore, the 70 reserve templates must remain hidden, active and available to their current intended-use consumers. The calendar expansion must clone their race/stage data into distinct scheduled race records; never flip their reserve visibility or repurpose their source rows.
- `public.race_category_rules` currently contains 10 classes: 1.1, 1.2, 1.HC, 1.Pro, 1.UWT, 2.1, 2.2, 2.HC, 2.Pro, 2.UWT.
- Existing category rules distinguish `one_day` and `stage_race`, so use two internal AMA codes (provisionally `1.AMA` and `2.AMA`) while displaying one user-facing category label, `Amateur`.
- Existing ranking-point rules are keyed by race_class_code and source_type. New AMA point rules must cover one-day finish and stage-race GC, stage finish, final mountain, final points, final young and leader-day sources as applicable.
- Existing race category seed is `supabase/migrations/20261007140000_race_category_rules_fresh_install_v1.sql`.
- Calendar UI entry point includes `src/pages/dashboard/CalendarPage.tsx`; normal calendar retrieval is backed by `get_race_calendar_entries_v1()`.
- Weekly climate data is available in `public.country_weather_weekly_normals` with country_code, week_of_year, avg_temp_c, avg_min_temp_c, avg_max_temp_c, precipitation, snow and wind fields.
- Existing reserve race category summary migration is `supabase/migrations/20261007141500_hidden_races_category_summary_v3.sql`.

## Important correction to earlier draft allocations
The first 51/19 proposal was too broad because eight of the 51 one-day reserves are TT/TTT formats. The current proposed split is 43 ordinary one-day road races + 7 suitable short stage tours to AMA; 8 ITT/TTT + 12 professional stage tours remain professional (50/20 total). All 70 actual reserve rows have overlapping national competition uses. Before assigning any reserve-derived copy to AMA or a professional class, audit every race's stages, route profile, current category, actual use, country climate and race-format suitability. A race being used as a national route template is not evidence that the source template can safely be made public.

## Implementation sequence
1. Complete read-only audit of all reserve rows, race stages, route profile details, race entry rules, existing season calendar conflicts, and weekly weather.
2. Build a reviewable 200-row calendar manifest (70 reserve-derived copies + 130 new concepts) outside production. Include exact dates, country/continent, category, stage count, individual prize fund, team limits, climate evidence and source-template ID where applicable.
3. Validate monthly continental coverage, 100/100 split across July–December Season 1 and January–June Season 2, January 1–5 exclusion, prize limits, stage limits and national-template preservation.
4. Implement AMA category rule rows for one-day and stage formats in a migration, with a conservative Tier 4-only eligibility policy enforced server-side and in the application preview/submit paths.
5. Implement AMA ranking and prize bucket rules; verify downstream award functions consume the new category codes.
6. Integrate calendar filters, race detail presentation, registration, rankings, finance, automation, notifications, season recurrence and localization.
7. Test on an isolated database and localhost. No production deployment or race publication until separately approved.

## Open design items requiring code/database verification
- Exact club tier enum/value used to identify Tier 4 and its authoritative source.
- All race application entry points and whether eligibility is centralized or duplicated.
- Prize bucket semantics and exact award function behavior for one-day and stage races.
- Which 20 reserve-derived competitions are suitable to retain as 1.2/2.2/2.1 after route and date audit.
- Which 50 reserve-derived competitions are suitable for AMA; preserve all source reserve rows regardless.
- City/route-level weather validation is stronger than country averages; use city/route evidence where available.


## Further verified integration findings
- The authoritative club tier enum is `public.club_tier` with values `worldteam`, `proteam`, `continental`, `amateur`. AMA eligibility must check `clubs.club_tier = 'amateur'`; do not infer eligibility from the legacy `world_tier` integer or division text.
- The current shared application eligibility helper `public.club_race_application_allowed_v1(uuid)` only excludes national/world championship race metadata and category codes. It does not enforce category-specific team tier eligibility.
- At least two application write paths exist: `public.apply_for_race_v1(uuid,uuid)` and `public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)`. The preview path `public.quote_race_application_pre_uwt_policy_v1(uuid,uuid)` also reports `can_apply`. All three must agree on AMA eligibility. Do not rely on a frontend-only disabled button.
- `public.get_race_application_preview_v1(uuid,uuid)` is another preview path and also needs consistent eligibility messaging.
- The ranking award generator `public.generate_race_ranking_point_awards_v1(uuid,uuid,boolean)` already resolves the class from `race_entry_rules.race_class_code` / `races.category` and joins `race_ranking_point_rules` by class and source_type. It can support AMA only when complete class/source/rank rows exist.
- The prize award generator `public.generate_race_prize_awards_v1(uuid,uuid,boolean)` resolves the class through `race_entry_rules` and joins `race_prize_bucket_rules`. It supports stage finish, final GC, final mountain, final points, final young and team buckets for stage races; for one-day races it currently generates the oneday_finish bucket (plus a team bucket). The requested one-day top-3 / places 4–20 / mountain / points split is not fully represented by existing one-day logic and requires a deliberate tested extension. Do not seed AMA prize buckets before that code path is ready.
- The prize bucket generator allocates percentages from the configured class bucket rules; all AMA bucket shares and rank distributions must sum to 100% and must never exceed the race fund after rounding.
- The current application submit paths are security-definer functions and must validate the authenticated user's ownership of the supplied club before trusting its tier. Preserve existing Saturn guards, national-race guards, registration V2 deadlines, and application status behaviour.

## Risk reclassification
This is **HIGH RISK** for production because it changes eligibility enforcement, rankings and financial award calculations, plus creates many future race records. The work must use an isolated database for migration and award tests. GitHub branch work can proceed directly; no live Supabase DDL/DML should be executed during this implementation phase.

## Current execution status
- GitHub branch created and initial audit document committed.
- Supabase investigation performed read-only.
- No production database changes, race clones, new race records, merges or deployments performed.
- Next implementation slice: write migration and focused SQL tests for category rules and AMA ranking points only; keep prize bucket and application-policy changes separate until their integration tests are ready.


## Implementation progress (branch-only, 2026-12-27)
- Added `supabase/migrations/20261227200000_add_ama_race_categories_and_ranking_points_v1.sql`.
  - Adds internal classes `1.AMA` and `2.AMA` with display label AMA – Amateur, one-day/stage formats, $20,000–$50,000 variable prize range, 4–6 riders/team, and provisional field sizes based on the closest existing low-category settings.
  - Adds the agreed AMA points schedule: one-day 5/3/2/1/1; stage GC 10/6/4/3/2/1/1/1/1/1; stage win 1; daily leader 0; final mountain 2; final points 2; final young 1.
  - Migration asserts that every comparable AMA point is strictly lower than the corresponding 1.2/2.2 point.
  - It deliberately does not seed prize buckets yet. Current one-day cash-award generation does not support the requested one-day top-20 + best-climber + points distributions. Do not apply this migration until prize support is completed.
- Added `supabase/migrations/20261227201000_enforce_ama_amateur_team_eligibility_v1.sql`.
  - Adds a database write-boundary trigger on `race_team_entries`.
  - Checks the actual participating club (`coalesce(participating_club_id, club_id)`) after the existing participating-club normalization trigger.
  - Rejects every non-`amateur` club attempting to enter `1.AMA` or `2.AMA`, regardless of application RPC path.
  - Uses the database's authoritative `club_tier` enum; Continental teams are excluded.
- Added `supabase/tests/ama_category_ranking_rules_test.sql` with isolated-database assertions for categories, exact point-row counts, lower-than-1.2/2.2 points, the AMA write guard and reserve-pool preservation.
- All changes are committed only to `feature/ama-category-200-race-expansion`. No Supabase migration was applied and no live rows were changed.

## Reserve-pool structural audit
The 70 active unpublished reserve templates are not interchangeable:
- 51 are one-day `1.2` races.
- 4 are `2.1` stage races.
- 15 are `2.2` stage races.
- Three stage templates exceed the requested AMA maximum of five stages: two `2.1` templates with 6 and 7 stages, and one `2.2` template with 7 stages. They must not be assigned to AMA without a separately validated route redesign. Keep their source templates untouched.
- The other 67 reserve templates have 1–5 stages and are structurally eligible for further AMA/professional suitability review, not automatically approved.
- This confirms a 50/20 reserve-derived allocation is a working format-based proposal, still subject to route, climate and intended-use checks. Retain the user's requirement that some remain professional and most become AMA.

## Remaining integration gates before migration deployment
1. Add race-detail preview/UI messaging so non-amateur teams see AMA races but cannot submit applications; retain the database trigger as the final enforcement boundary.
2. Extend the one-day cash-prize generator to distribute funds across the top 20, with approximately 50% to the top three, a larger best-climber award and a smaller points award; prove the total equals the individual race fund after rounding.
3. Add and verify AMA stage-race prize buckets and ensure the generator handles 1–5 stages without duplicate or missing payouts.
4. Audit all 70 reserve templates' stage routes, current category, route climate, and existing national/national-association use before assigning calendar copies.
5. Produce and validate the 200-row manifest (70 reserve-derived + 130 new) against the monthly continental coverage, seasonal split, Jan 1–5 exclusion, weather, stage-count and per-race prize constraints.
6. Isolated PostgreSQL migration/trigger/award tests and application-path tests; then frontend build/tests. No production deployment until separate approval.


## Isolated test environment availability
- Supabase project listing currently exposes only the production ProPeloton Manager project; no existing development branch is available.
- Supabase development branch creation requires explicit cost confirmation. Current quoted compute charge is **$0.01344/hour** (approximately $0.32/day if left running continuously). No branch was created and no charge incurred.
- No migration has been applied to production. The branch-only migration/test files are ready for isolated validation once an approved test database is available.
- GitHub Actions returned no workflow runs for this feature branch; repository CI is not currently providing automated validation for these commits.


## Temporary Supabase branch created and first isolated checks (2026-12-27)
- User explicitly approved the temporary branch at $0.01344/hour.
- Created branch `ama-category-isolated-test`, ref `jsddacajoadjiggtlbdx`, EU Central 2, PostgreSQL 17.12. It is non-persistent and has no production data.
- Important environment discovery: this Supabase branch was provisioned with an empty schema and no migration history; it did not automatically receive the production schema/migrations. Production remains untouched.
- To validate the new DDL safely, created a minimal isolated schema harness on the branch matching the relevant category/ranking/race/team-entry/club structures and seeded synthetic baseline 1.2/2.2 points plus 70 synthetic unpublished reserve rows. This is a focused SQL harness, not a full clone of the production schema.
- Applied AMA category/ranking migration successfully to the isolated harness.
- First guard test exposed a trigger-name mismatch: the migration dropped `zz_ama_amateur_team_eligibility_v1` but initially created `trg_ama_amateur_team_eligibility_v1`. Fixed the migration to create the `zz_` trigger so it runs after participating-club normalization, then reapplied the corrected migration to the test branch.
- The committed SQL verification test now passes against the harness.
- Additional behavioral checks passed:
  - Amateur team successfully inserted into both 1.AMA and 2.AMA.
  - Continental team rejected from 1.AMA.
  - WorldTeam rejected from 2.AMA.
  - Continental team remains eligible for a non-AMA 1.2 race.
  - Updating an existing AMA entry to a non-amateur participating club is rejected.
  - Final verification: 2 AMA category rows, 5 one-day points rows, 15 stage points rows, 3 successful synthetic race entries, 0 invalid non-amateur AMA entries.
- This validates the category/ranking DDL and trigger behavior within the minimal harness only. It does not yet validate the migration against the complete production schema, actual application RPCs, UI, race award generator, or real reserve records.
- The isolated branch is still running and accruing $0.01344/hour. Delete it after the remaining isolated checks are complete to stop the charge.


## AMA prize-distribution implementation (branch-only, 2026-12-27)
- Added `supabase/migrations/20261227202000_add_ama_prize_distribution_v1.sql`.
  - Seeds 1.AMA one-day buckets: 85% one-day finish top 20, 10% mountain, 5% points. The rank vector allocates 50% of the total race fund to places 1–3 and 35% to places 4–20.
  - Seeds 2.AMA stage buckets using the existing 2.2 architecture: 45% final GC, 8% mountain, 10% points, 8% team, 4% young rider, 25% stage finishes. Bucket shares total 100%.
  - Extends the existing prize award generator only for 1.AMA so final one-day mountain and points classifications are paid. Existing professional one-day categories retain their current behavior.
- The first isolated award test exposed a rank-vector shortfall (the one-day finish vector summed to 98.8235%, leaving $300 unpaid on a $30,000 race). Corrected the rank-4 allocation so places 4–20 receive exactly 35% of the total fund.
- The next isolated test exposed normal per-award rounding drift in stage-race payouts (+$2 on a $30,000 fixture). Added `supabase/migrations/20261227203000_reconcile_ama_prize_rounding_v1.sql`:
  - On final AMA generation only, compares all non-cancelled awards with the configured prize fund.
  - Applies any small residual to the lowest pending award (prefers last-place finish awards); never edits paid awards.
  - Fails closed if no pending award can safely absorb the residual or if the adjustment would make an award negative.
- Added `supabase/tests/ama_prize_distribution_rules_test.sql` for bucket shares, 50%/35% top-20 split, mountain/points shares, stage bucket totals and rounding guard.
- Isolated Supabase branch test results:
  - One-day AMA $30,000 fixture: total awarded $30,000; top three $15,000; places 4–20 $10,500; mountain $3,000; points $1,500.
  - Two-stage AMA $30,000 fixture: total awarded exactly $30,000 after rounding reconciliation.
  - The first incomplete stage fixture intentionally had missing rank rows and underpaid; after adding complete classification rows for all configured prize ranks, the final test passed. This is expected because the generator only pays actual ranked finishers.
  - The read-only AMA prize configuration regression test passed.
- Read-only production trigger audit confirms the AMA guard trigger name sorts after the existing participating-club normalization trigger and national-race guard, so it checks the normalized participating club. No production writes were performed.
- These tests use synthetic data in the minimal isolated schema harness. They do not prove compatibility with the complete production schema or full real race settlement lifecycle.
- Current AMA prize implementation remains on the feature branch only. Do not merge or deploy without the user's separate approval.


## Application eligibility integration slice (branch-only, 2026-12-27)
- Production read-only audit found the existing shared race eligibility helper `club_race_application_allowed_v1(race_id)` has no club argument and therefore cannot enforce AMA team-tier eligibility by itself.
- Added `supabase/migrations/20261227204000_enforce_ama_application_preview_eligibility_v1.sql`.
  - Adds `club_race_application_allowed_for_club_v1(race_id,club_id)`, preserving all existing national-race restrictions while requiring `clubs.club_tier='amateur'` for 1.AMA/2.AMA.
  - Updates both application submit RPCs (`apply_for_race_v1`, `submit_race_application_pre_uwt_policy_v1`) to reject ineligible teams before attempting the write.
  - Updates the registration quote RPC to return `can_apply=false` and a clear Tier 4-only explanation for non-amateur teams.
  - Adds explicit `team_tier_eligible` and `eligibility_message` fields to the legacy application preview payload.
  - The database write-boundary trigger remains the final defense if another or future write path is introduced.
- Isolated helper behavior test passed using synthetic rows: amateur team allowed in AMA; continental team rejected from AMA; continental team remains eligible for ordinary 1.2.
- Production trigger ordering audit: `trg_race_team_entries_participating_club` sorts before `zz_ama_amateur_team_eligibility_v1`, so the AMA guard reads the normalized participating-club identity. Existing national-race and other BEFORE triggers remain in place.
- Limitation: the full application-RPC replacement migration has been committed but not applied to the minimal harness because it lacks the full production schema and dependencies. Its full PL/pgSQL compilation, ownership/security behavior, frontend integration and end-to-end UI test remain release gates. Production was only queried read-only during this work; no production function or table was modified.
- Roadmap ticket `Amateur Racing Category & 200-Race Calendar Expansion` already existed. Updated it to **Development / High priority** and added implementation progress notes. No duplicate ticket created.


## Reserve pool audit completed (2026-12-27)
- Added `docs/ama-category-expansion/reserve-audit.md` with all 70 current active, unpublished reserve races and a provisional category assignment.
- The proposed split is 50 reserve-derived AMA races and 20 professional reserve races:
  - AMA: 43 ordinary one-day road races (1.AMA) + 7 short stage tours (2.AMA).
  - Professional: 8 one-day TT/TTT races (remain 1.2) + 5 TT/TTT stage tours + 7 other stage tours (remain/review as 2.1/2.2).
- Selected AMA reserve stage tours: Vuelta de Bolivia, Bahamas Islands Tour, Tour of Botswana, Tour of Madagascar, Pakistani Tour, Tour of Turkmenistan, Tour of Zimbabwe. Each is 2–4 stages.
- All 70 reserve templates have been inventoried. 62 are marked for national-championship use, 25 national-association use, and all 70 general reserve. The plan preserves these source records and uses calendar copies; no reserve source has been modified or published.
- The 43 ordinary one-day AMA candidates include 16 without KOM points and 3 without intermediate sprints. These require a route-specific review; add a realistic KOM only where elevation/road geometry supports it. A finish-based points classification can remain available without an intermediate sprint.
- Country weather normals cover all reserve countries (53 weekly records each). A preliminary screen found December unsuitable for several colder/high-altitude countries; the exact candidate-month screen and restrictions are documented in the reserve audit.
- This remains a provisional category split pending stage-by-stage route validation, climate-at-route/elevation review, and final calendar spacing across continents/months.

## Supabase branch status and cost
- The temporary branch's preview project is active and accepts SQL, but its branch status later reported `MIGRATIONS_FAILED`. Logs show the branch initially started without `supabase_migrations.schema_migrations` and without the production schema. The branch was therefore not a full clone of production.
- Focused tests were run on a minimal synthetic schema harness. This is valid for isolated logic checks but not sufficient for full production-schema validation.
- The application-RPC integration migration (`20261227204000_enforce_ama_application_preview_eligibility_v1.sql`) has been committed but not applied to the branch because the harness lacks the full production schema and dependencies.
- No production schema or application function has been changed. The roadmap ticket is in Development / High priority.


## Calendar and race-detail UI integration (branch-only, 2026-12-27)
- Added shared `src/lib/raceCategoryLabel.ts`:
  - `1.AMA` and `2.AMA` both display as `AMA – Amateur`.
  - A club is eligible for AMA only when its club tier is `amateur`; ordinary categories remain unaffected.
- Added unit tests for display labels and Tier 4 eligibility.
- Updated CalendarPage to load the current club's `club_tier`; non-amateur teams see AMA races as watch-only, while Tier 4 amateur teams retain the ordinary application status. Category filters and race badges show the shared AMA label.
- Updated RaceDetailPage to show the shared AMA label and include AMA in the existing registration-timeline note.
- Updated the GitHub eligibility workflow and added `.github/workflows/ama-category-ci.yml` to run the AMA policy tests and production build on this feature branch/PR.
- Opened draft PR #365: https://github.com/bracko87/ProPeloton-Manager/pull/365. It is intentionally draft and must not be merged or deployed.
- GitHub Actions checks have started for PR #365; final results are pending.
- The temporary Supabase branch was deleted after the focused SQL checks to stop the $0.01344/hour charge. No branch remains and no further hourly charge should accrue. Full production-schema validation is still outstanding; do not infer it from the synthetic harness tests.


## First new-route research batch
- Added `docs/ama-category-expansion/route-research-batch-01.md`.
- Three route candidates have source-backed distances/elevation: Kigali–Musanze (112.8 km / 2,198 m), Atherton–Port Douglas via the Tablelands (123 km / 1,250 m option; 204 km / 2,000 m longer option), and Ambato–Latacunga (139 km / 1,738 m).
- Belgrade–Novi Sad and Issyk-Kul remain provisional because the available route evidence needs a paved-road extension or GPX/stage split before seeding.
- No race dates, sprint/KOM kilometre markers or production race rows were created from this research batch.
- GitHub CI passed for the UI/category branch at commit `061ec226`: AMA category regression, unit tests, production build and i18n; existing club application eligibility, premium localization, infrastructure/finance/premium UI, Youth Academy, race connection recovery and transfer market alert checks also passed.
- The separate Race engine validation workflow failed at its unrelated summit source-pin check: unchanged `universal-race-stage-runner` did not contain the expected pinned `buildProductionRaceInputScenarioV1.ts` source. This PR does not modify race-engine worker files. Keep this failure visible and do not suppress it.
- A new run is queued for the latest route-document commit; the latest confirmed passing AMA workflow is commit `061ec226`.


## Second route research batch
- Added `docs/ama-category-expansion/route-research-batch-02.md`.
- Three strong route candidates with organizer-published distance/elevation/points:
  - Kaohsiung–Meinong Hakka Road Classic, Taiwan: 146.4 km, 3 KOM, 3 sprints (official Tour de Taiwan route summary).
  - Iida Highlands Circuit Classic, Japan: 120.9 km, 2,981 m ascent, 3 sprint points and 3 Cat.1 KOM markers (official Tour of Japan organizer).
  - Sagamihara–Toriibara Hills Classic, Japan: 107.5 km, 1,922 m ascent, 3 sprint points and 3 Cat.2 KOM markers (official Tour of Japan organizer).
- Flat circuit leads: Taipei Riverside 83.2 km (official source: 8 × 10.4 km, three sprint points; short for AMA unless extended safely) and Tokyo Oi Wharf 104 km / 73 m with three sprint points and no KOM.
- Taoyuan–North Coast is a research lead only because indexed official evidence does not expose a complete route/distance/profile. Qinghai Lake 8-stage, 1,323.3 km is explicitly excluded from AMA as-is because it exceeds the 2–5 stage limit and is high-altitude.
- Across route batches 01–02, five routes are sufficiently grounded to proceed to detailed GPX/roadbook extraction (three from batch 01 and three from batch 02 are listed as strong; one route candidate overlaps a one-day route concept and route variants remain pending). None is yet approved for race seeding.
- Latest CI on commit `8d95d85`: AMA category regression, club eligibility, production build/i18n and other relevant build checks passed; race-engine validation separately failed in unchanged summit source-pin validation. Route batch 02 is documentation-only; its AMA workflow is queued.


## Third route research batch
- Added `docs/ama-category-expansion/route-research-batch-03.md`.
- Three additional strong Japan candidates, all from the official Tour of Japan 2025 organizer roadbook:
  - Keihanna Hills Circuit: 103.6 km / 2,181 m; 2 sprint points and 2 Cat.2 KOM points.
  - Inabe Bairin Park: 127.0 km / 2,176 m; 2 sprint points and 2 Cat.2 KOM points.
  - Mino Paper Valley: 137.3 km / 1,471 m; 3 sprint points and 2 Cat.2 KOM points.
- Taiwan Romantic Route 3 is a further strong corridor candidate: 154.3 km, 2 sprints and 2 categorized climbs, but exact endpoints and marker kilometre points require official map/profile extraction.
- Route research batches 01–03 are now committed. These contain candidate routes, not race seeds. No dates, race rows, reserve changes, financial entries or exact sprint/KOM markers have been added to the application.
- CI on commit `f798d87` was passing for AMA category regression and related checks; a new run is in progress for the route documentation changes. The separate race-engine summit pin check remains a known failure in unchanged worker code.


## Fourth route research batch
- Added `docs/ama-category-expansion/route-research-batch-04.md`.
- Seven Malaysia route candidates extracted from the official 2025 Le Tour de Langkawi race manual, with city endpoints, competitive distances and source sprint/KOM kilometre markers:
  - Kuah Island Loop: 96.7 km, three sprints, Cat.4 climb at Bukit Malut.
  - Padang Besar–Kepala Batas: 166.1 km, three sprints, no KOM listed.
  - Gerik–Pasir Puteh: 198.2 km, three KOM and three sprint markers; flagged as a very long amateur one-day candidate.
  - Kuala Terengganu–Kemaman: 141.5 km, three sprints and a Cat.4 rise.
  - Temerloh–Fraser's Hill: 123.1 km, three sprints and two climbs including a summit finish.
  - Shah Alam–Port Dickson: 123.5 km, three sprints, no KOM listed.
  - Tangkak–Kuala Lumpur: 180.2 km, three sprints and three KOM markers.
- Four Colombia corridor leads added from the Colombian Cycling Federation's 2025 Vuelta a Colombia announcement; their elevation and intermediate points remain unverified, so they are not yet approved.
- Route totals/elevation gain still need GPX extraction; source stage profiles and intermediate points are not a substitute for a complete GPX-derived ascent figure.
- The live reserve audit found 24 one-day reserve templates without KOM markers (not the 16 previously noted). The 24 include TTs and flat road races; no artificial climbs should be added. Updated reserve audit document.
- The reserve audit name table contains a partial transcription of the 51 one-day reserve names due a truncated connector response; the complete 51-row export must be reconciled before per-race classification. Live stage-profile counts separately confirm 43 road profiles and 8 TT/TTT profiles.
- Latest route batch commit `8c9cc328`; no production race records or reserve source rows were modified.


## Fifth route research batch
- Added `docs/ama-category-expansion/route-research-batch-05.md`, focusing on North America and Africa.
- Strong route candidates with organizer-published distance, climb and sprint data:
  - Silver City Inner Loop, New Mexico: 122.6 km, 1,762 m ascent, 3 Cat.3 KOMs and 2 sprint points. Safety review required for narrow roads, technical descent and railroad crossing.
  - Rusizi–Huye, Rwanda: 144 km, 3,348 m ascent, 3 KOMs and 1 sprint point. Roadbook warns of multiple fast/curvy descents.
  - Rubavu–Karongi, Rwanda: 95.1 km, 3 KOMs and 2 sprint points; GPX total ascent still to extract. Several fast/curvy descent warnings.
- Canada and Colombia corridor leads documented but held until their official GPX/profile and climb/sprint marker data are obtained.
- No race dates or calendar records were added.


## Updated reserve split proposal (2026-12-27)
- The 50 AMA / 20 professional split is supported by the live format audit: 43 ordinary one-day road races + 7 suitable short stage tours to AMA; 8 ITT/TTT and 12 professional stage tours remain professional.
- Proposed split from the live structural audit: 43 road-race 1.2 reserves + 7 suitable 2.2 short tours become AMA copies; 8 ITT/TTT 1.2 reserves + 12 professional stage tours remain professional. Total 50 AMA reserve-derived + 130 new AMA + 20 professional = 200.
- In the half-year schedule, each season receives 25 AMA reserve copies + 10 professional reserve copies + 65 new AMA, preserving 100 races in each half-year.
- This is a proposal only. Confirm TT support, route quality, climate, calendar conflicts and national competition uses before seeding copies.


## Live climate-screen work (2026-12-27)
- Added `reserve-climate-screen.md` from read-only production queries against `country_weather_weekly_normals`.
- 70 reserve templates span 56 country codes. 36 countries pass the coarse country-level 15–40°C / zero-snow test in all 12 months; 5 have only 1–5 passing months.
- Four country codes have no usable month under the coarse screen: AS, ER, TJ, VU. AS/ER/VU have no weather-normal rows; TJ has weekly normals but only two individual weeks pass and no complete month meets the four-week test.
- This is not route/date approval. Rain, wind, altitude, local microclimate, storm season and exact date forecast must be checked for each route.
- The weather table contains 53 weekly rows for most countries; week 53/month boundary handling must be reconciled before exact scheduling.
- The live structural audit confirms 56 unique reserve countries (70 templates); earlier country-level summaries should not be mistaken for 70 distinct countries.
- Corrected annual calendar totals in the allocation plan: 180 AMA (50 reserve copies + 130 new) and 20 professional reserve copies = 200.
- Corrected Rwanda route batch 05: Rubavu–Karongi has 2,148 m D+ in the official stage summary. Rusizi–Huye has a conflicting 3,348 m detailed-stage figure vs 3,742 m summary figure; leave unresolved until GPX/organizer confirmation.


## Final reserve format correction (2026-12-27)
- The 51 one-day reserve templates are not all ordinary road races: live `race_stages.profile_type` counts are 8 all-rounder, 8 climber, 12 puncheur, 15 sprinter, 6 team_time_trial and 2 time_trial.
- Keep the 8 ITT/TTT templates in 1.2; the AMA one-day prize model is road-race finish/mountain/points and must not be forced onto specialist time trials.
- AMA reserve proposal: 43 ordinary one-day road races + 7 suitable short stage tours = 50.
- Professional reserve proposal: 8 ITT/TTT + 12 stage tours = 20.
- Annual total with 130 new AMA races: 180 AMA + 20 professional = 200. Each half-year: 25 AMA reserve + 10 professional reserve + 65 new AMA = 100.
- The earlier 51/19 split is withdrawn. No production reserve or calendar data was changed.


## Colombia route research batch 06
- Added `route-research-batch-06.md`.
- Yopal–Alto del Porvenir: official federation route, 152.7 km, mountain finish; D+ and sprint/KOM markers pending official planimetry/GPX.
- Armenia–Cali: official federation corridor, 185.2 km, with altimetry endpoints around 1,522 m and 1,020 m; long one-day alternative, full ascent and sprint schedule pending.
- Sopó–Bogotá: upgraded from a corridor-only lead to official planimetry evidence for 137 km, three intermediate sprints (16.7, 47.8, 107 km) and three KOM points (31.5 Cat.3, 59.5 Cat.4, 126.9 Cat.3). High-altitude weather validation required.
- No dates or production calendar entries were created.


## Route research batch 07 — Greece, China and Brazil
- Added `route-research-batch-07.md`.
- Patras–Agrinio (Greece): 140.39 km, 1,243 m ascent; intermediate sprints at 39.1 and 86.78 km; KOM at 113.13 km.
- Delphi–Chalkida (Greece): 151.78 km, 1,619 m ascent; source checkpoint discrepancy for Petra sprint needs GPX reconciliation.
- Huangshan three-stage tour (China): 140 + 120 + 101 km = 361 km; stage 2 includes sourced KOM/sprint points, stages 2–3 still need full GPX/point extraction.
- Cunha (Brazil): 110 km / 2,400 m, source event reports fully closed roads; exact GPX and sprint/KOM markers pending.
- Taiwan KOM Pacific Coast Classic: 203 km / 2,300 m, held pending one-day distance ceiling.
- These remain research candidates; no dates or calendar records were created.


## Route research batch 08 — Oceania, South America, Asia and Africa
- Added `route-research-batch-08.md`.
- Geelong (Australia): 142.4 km circuit; profile locates two Challambra QOM points at 111.9 and 132.9 km; full ascent/sprints pending.
- Punta del Este (Uruguay): 123.4 km / 1,038 m; windy mixed coastal course.
- Paracas (Peru): 116 km; reported ascent differs (653 vs 662 m); desert wind exposure.
- Manta (Ecuador): 115.3 km / 1,632 m; El Aromo climb around km 66, exact marker pending.
- Bali (Indonesia): 137.4 km / 2,230 m; Kintamani climb, endpoint/checkpoints pending.
- Tokyo Tama (Japan): 133.8 km Musashino-no-mori Park to JR Ome Station; elevation pending.
- Kigali (Rwanda): 8 × 15.1 km = 119.3 km, 2,435 m; repeated Kigali Golf and Kimihurura climbs.
- Colonia (Uruguay): 125 km / 900 m; Rio San Juan climb near km 36.
- These remain route candidates; no dates or calendar records were created.


## Route research batch 09 — Southern Africa and China
- Added `route-research-batch-09.md`.
- Cape Peninsula (South Africa): 109 km traditional Cape Town Cycle Tour route; exact elevation/checkpoints pending GPX.
- Wellington–Du Toitskloof (South Africa): five-stage Tour du Cap template, 464 km / 5,245 m; Stage 4 is 132 km / 1,983 m to Du Toitskloof Pass; includes a hill-climb ITT, so requires AMA TT engine/prize validation before classification.
- Emeishan–Leshan (China): 100 km / 1,060 m, exact city/corridor sequence confirmed by official event regulations; GPX profile/checkpoints pending.
- No race dates or calendar records were created.


## Route research batch 10 — Taiwan
- Added `route-research-batch-10.md`.
- Southern Taiwan Hakka Heritage Tour: two-stage proposal, 146.4 km Fo Guang Shan Buddha Museum → Kaohsiung National Stadium (3 climbs, 3 sprints) and 121.4 km Meinong Hakka Cultural Museum → Liudui Hakka Cultural Park (2 sprints); combined 267.8 km. Total ascent and exact checkpoint kilometres pending organizer profiles/GPX.
- Taiwan Romantic Route 3 Road Classic: 154.3 km, two sprints, two categorized climbs; Cat.1 KOM at 84.1 km. Exact start/finish and second climb position pending.
- Taipei City Eight-Lap Circuit Classic: 83.2 km, 8 × 10.4 km, sprints at 20.8, 41.6 and 62.4 km; minimum-distance and circuit verification pending.
- These add Asian candidates but are not seed-ready; no dates or calendar records were created.


## Monthly six-continent allocation baseline
- Added `monthly-continental-allocation.md`.
- The 130 new AMA races are split 65 in Jul–Dec (Season 1) and 65 in Jan 5–Jun (Season 2); 10–11 new races per month.
- Every month contains at least one new race on each continent (Africa, Asia, South America, North America, Europe, Oceania).
- Annual continent targets: Africa 30, Asia 26, South America 20, North America 18, Europe 18, Oceania 18.
- The full annual structure is 50 AMA reserve copies + 130 new AMA + 20 professional reserve copies = 200. Each half-year is 25 AMA reserve + 65 new AMA + 10 professional reserve = 100.
- This is a monthly allocation baseline only, not a dated calendar. Exact race/date selection still requires real route and climate validation. January 1–4 remain empty; December route average must be 15–40°C.

## Race-engine validation failure — exact diagnosis (not changed)
- Latest race-engine workflow job failed at `scripts/verify-summit-worker-pins.mjs`, before all later race-engine checks ran.
- The assertion reports `universal-race-stage-runner: missing pinned primary module buildProductionRaceInputScenarioV1.ts`.
- Repository inspection shows the module exists at `src/universal-race-engine/buildProductionRaceInputScenarioV1.ts`. The failure is a **worker URL pin mismatch**, not a missing module: the runner imports this module from commit `38c7635fd9727b85aee1b1d843cd14963a2a0885`, while the verifier expects the `RELEASE_SHA` `878aa8ae0db95d97fa5385513d2c1394e3a791a2` for that module.
- The worker and verifier were not changed because this is unrelated to AMA and requires a separate race-engine provenance review. Do not weaken or bypass the pin assertion.


## AMA stage-race field cap correction
- Aligned `2.AMA` with the user's 12–18 team target: target 14, minimum 8, maximum 18. Previously it was capped at 16.
- Updated the category migration and SQL regression test to assert the stage AMA maximum is 18.


## Prize settlement safety review — 2026-12-27
A source review of the proposed AMA prize generator found two correctness risks; both are corrected in the feature migration and covered by the SQL regression test:
1. Conflict upserts could previously update an already-paid award. All five upsert branches now update only rows whose existing award status is `pending`; paid awards remain immutable.
2. The rounding reconciler could absorb a missing classification bucket or incomplete results into an arbitrary last-place award. It now permits only a bounded integer-rounding residual (based on award-row count) and raises an exception for larger gaps. In particular, if a one-day route has no mountain classification, the missing 10% cannot be silently redistributed: a route-level prize policy must explicitly allocate it before that race can settle.
The isolated Supabase branch `ama-isolated-validation` reached `MIGRATIONS_FAILED` during provisioning. Its project reference is not yet accessible through the project lookup, so no migration has been applied to it. Do not retry on production. Diagnose the branch provisioning/migration replay separately before isolated execution.


## One-day AMA prize fallback for routes without KOM/sprint classifications
- Corrected the one-day AMA prize generator so the 10% mountain bucket and/or 5% points bucket is reallocated to the top-20 finish distribution when the corresponding classification does not exist for that race.
- Normal race with both classifications keeps the requested 85% finish / 10% mountain / 5% points split.
- No-KOM route becomes 95% finish / 5% points; no-points route becomes 90% finish / 10% mountain; route with neither becomes 100% finish.
- Added SQL regression assertions for both absence cases. This prevents a valid flat route from failing prize settlement solely because it has no mountain classification.
- Branch diagnosis: Supabase preview branch was initially empty because the repository migration chain has not recreated the complete production schema on the no-data branch. The first provisioning attempt logged SQLSTATE 22004, `query string argument of EXECUTE is null`, in an older dynamic patch migration when its target function was absent. The migration file is now a direct `CREATE OR REPLACE FUNCTION` implementation, but the branch still reports no public tables / no migration history through the connector. Needs a GitHub integration/branch migration workflow check; do not apply AMA DDL to production as a workaround.
