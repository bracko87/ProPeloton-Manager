# AMA category and 200-race expansion

## Working branch
`feature/ama-category-200-race-expansion`

## Scope
- 200 additional annual calendar competitions.
- 70 existing hidden reserve race templates are included by creating scheduled calendar copies; do not expose or mutate the reserve templates themselves.
- 130 entirely new race concepts.
- Target split: 180 AMA competitions (50 reserve-derived + 130 new) and 20 professional competitions derived from reserves.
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
The earlier 50/15/5 reserve classification is a planning target only, not a verified classification. All 70 actual reserve rows have overlapping national competition uses. Before assigning any reserve-derived copy to AMA or a professional class, audit every race's stages, route profile, current category, actual use, country climate and race-format suitability. A race being used as a national route template is not evidence that the source template can safely be made public.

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
