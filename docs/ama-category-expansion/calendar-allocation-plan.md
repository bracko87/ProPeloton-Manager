# 200-race calendar allocation plan

## Calendar scope

Treat the requested 200 races as the complete 12-month expansion window:
- **Season 1:** July 1–December 31 — 100 races.
- **Season 2:** January 5–June 30 — 100 races.
- No new Season 2 race before January 5, to preserve the user preparation window.
- December races must be in countries/regions with a country-level monthly mean of 15–40°C and no meaningful snow risk. Route/elevation-specific checks remain mandatory.

## Source and category totals

| Source | AMA | Professional | Total |
|---|---:|---:|---:|
| Existing reserve pool (provisional classification) | 50 | 20 | 70 |
| New race creation | 130 | 0 | 130 |
| **Total** | **180** | **20** | **200** |

The 130 newly created races are all AMA. The reserve source records remain unchanged and unpublished; calendar instances are to be copied from reserve templates only after route and date validation.

## Half-year allocation

| Period | AMA reserve copies | Pro reserve copies | New AMA races | Total |
|---|---:|---:|---:|---:|
| Season 1 Jul–Dec | 25 | 10 | 65 | 100 |
| Season 2 Jan 5–Jun | 25 | 10 | 65 | 100 |
| **Total** | **50** | **20** | **130** | **200** |

This produces 90 AMA races and 10 professional reserve races in each half-year.

## Monthly capacity targets

Use 16–17 races per month. These are capacity targets, not final dates:

| Month | Target races | Scheduling constraint |
|---|---:|---|
| July (S1) | 16 | Avoid high-heat routes; prioritize cooler/mountain climates where suitable |
| August (S1) | 17 | Keep all continents represented; avoid extreme heat and high-altitude cold |
| September (S1) | 17 | Maintain non-European choices |
| October (S1) | 16 | Use seasonal shoulder windows; avoid cold highlands |
| November (S1) | 17 | Favor tropical/subtropical and Southern Hemisphere locations |
| December (S1) | 17 | Only monthly mean 15–40°C and low snow risk |
| January (S2) | 16 | First race no earlier than January 5; use Southern Hemisphere/tropical routes |
| February (S2) | 17 | Keep all continents represented |
| March (S2) | 17 | Keep all continents represented |
| April (S2) | 16 | Suitable transition month for Central Asia and higher elevations |
| May (S2) | 17 | Avoid early extreme heat in desert routes |
| June (S2) | 17 | Avoid extreme heat in desert/tropical lowlands; use suitable highlands |

## Geographic balance

- Every month must contain at least one AMA race in each represented continent: Africa, Asia, Americas, Europe, and Oceania.
- The calendar should not become Europe-heavy. The reserve pool is already concentrated in Africa (36), Asia (16), Americas (10), Oceania (5), and Europe (3); new races should correct any monthly gaps rather than add more European volume.
- A team's local-region options should be available every month. Avoid a design where teams from one continent have no nearby AMA race for multiple consecutive months.
- Overlap dates deliberately only where that gives local teams alternatives. Avoid forcing amateur teams into expensive intercontinental travel.

## AMA competition rules

- User-facing category: **AMA – Amateur** (one display label for one-day and stage formats).
- Internal class codes: `1.AMA` (one-day) and `2.AMA` (stage race).
- Only `clubs.club_tier = 'amateur'` (Tier 4) can enter. Continental, Pro and WorldTour teams remain eligible for ordinary categories, but cannot enter AMA.
- Race field: 12–18 teams; target 14–16 where practical.
- Stage count: one-day or 2–5 stages only.
- Prize fund: $20,000–$50,000, varied by race. One-day races generally $22,000–$30,000; stage races $27,000–$50,000.
- UCI points: strictly below corresponding 2.1/2.2 levels.
- One-day distribution: 50% to places 1–3, 35% across places 4–20, 10% best climber, 5% points classification. If a race genuinely has no KOM classification, route/prize policy must explicitly determine how that bucket is redistributed; do not silently pay it to one arbitrary rider.
- Stage-race prize shares: 2.AMA category buckets sum to 100%; the current proposed profile is 45% GC, 8% mountain, 10% points, 8% team, 4% young rider, 25% stage finishes. Validate against complete race settlement.

## Route authoring standard

Every stage must have:
- Real start and finish cities, in the correct order.
- A plausible road route with researched distance and elevation gain.
- Terrain/profile matching the actual geography (sprinter, puncheur, climber, all-rounder, ITT/TTT only where appropriate).
- Intermediate sprint points where the road/format supports them.
- KOM points only where a real climb exists; category and summit position must fit the elevation profile.
- No fabricated elevation or impossible city-to-city routes.
- Race date climate review using the stored weekly weather normals plus route elevation; country-average temperature alone is only a first screen.
- Different sponsor/region/city-based race names, not generic fictional titles.

## Release gates

1. Finalize reserve category assignments and preserve the source pool.
2. Complete route-level audit for the 50 AMA reserve copies, including 24 one-day reserve templates without KOM markers; distinguish flat road races from time trials and do not invent climbs.
3. Research and author 130 new AMA race proposals, 65 for each half-year.
4. Verify every monthly continent balance, temperature window, race overlap, team count, prize fund, points and stage limit.
5. Seed the 200 calendar copies on the feature branch only.
6. Run calendar visibility, application eligibility, race registration, race-engine, classification, prize and finance regression.
7. Only then request separate approval for production migration/deployment.

No production calendar rows have been inserted or modified by this planning document.
