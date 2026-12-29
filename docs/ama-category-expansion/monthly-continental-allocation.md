# 200-race calendar — monthly continental allocation blueprint

Status: planning baseline only; **not a dated calendar and not approval to publish**.

## Annual totals

| Competition source | Season 1 Jul–Dec | Season 2 Jan 5–Jun | Annual |
|---|---:|---:|---:|
| AMA copies from reserve pool | 25 | 25 | 50 |
| New AMA races | 65 | 65 | 130 |
| Existing professional reserve copies (1.2/2.1/2.2) | 10 | 10 | 20 |
| **Total races** | **100** | **100** | **200** |

The 50 AMA reserve copies are 43 ordinary one-day road races + 7 suitable short stage tours. The 20 professional reserve copies are 8 one-day ITT/TTT + 12 stage tours. Reserve source rows remain hidden and unchanged; scheduled races must be independent copies.

## Monthly distribution of the 130 new AMA races

Every month has at least one new AMA race on each of the six continents. The 10-race months are June and December; all other months have 11 new AMA races. The split is exactly 65 in July–December and 65 in January–June.

| Month | Africa | Asia | South America | North America | Europe | Oceania | New AMA total |
|---|---:|---:|---:|---:|---:|---:|---:|
| January | 5 | 2 | 1 | 1 | 1 | 1 | 11 |
| February | 3 | 4 | 1 | 1 | 1 | 1 | 11 |
| March | 3 | 2 | 3 | 1 | 1 | 1 | 11 |
| April | 2 | 2 | 1 | 2 | 2 | 2 | 11 |
| May | 2 | 2 | 2 | 2 | 2 | 1 | 11 |
| June | 2 | 2 | 2 | 1 | 1 | 2 | 10 |
| July | 2 | 2 | 1 | 2 | 2 | 2 | 11 |
| August | 3 | 2 | 2 | 2 | 1 | 1 | 11 |
| September | 2 | 2 | 2 | 1 | 2 | 2 | 11 |
| October | 2 | 2 | 1 | 2 | 2 | 2 | 11 |
| November | 2 | 2 | 2 | 2 | 2 | 1 | 11 |
| December | 2 | 2 | 2 | 1 | 1 | 2 | 10 |
| **Annual total** | **30** | **26** | **20** | **18** | **18** | **18** | **130** |

This gives Africa and Asia additional opportunities while still guaranteeing every continent a new AMA event every month. It is a distribution target, not a claim that every country can safely host in every month.

## Date and climate rules

1. Season 1 new races are scheduled only between July 1 and December 31.
2. Season 2 new races are scheduled only between January 5 and June 30. No event in the first four days of January.
3. For each race, choose the actual city/route and only then validate daily/weekly climate normals along the full route and at route elevation.
4. Target route-period mean temperatures within 15–40°C. Reject routes with material snow risk; do not rely on a national average where altitude, coastal wind, desert heat, monsoon or microclimate materially changes exposure.
5. The December rule is strict: route-period average must be at least 15°C and no more than 40°C. This excludes cold northern/high-altitude December routes.
6. Every stage in a multi-day race must pass climate review for its own date and route. A multi-stage event must be 2–5 stages; no AMA event may exceed five stages.
7. Keep each month geographically varied, and avoid scheduling the same small region repeatedly if it forces teams from other continents into expensive travel.
8. Check existing professional calendar conflicts and national competition windows before fixing dates. Avoid deliberately overlapping with major races as the primary participation-control mechanism.

## Participation and category rules

- AMA is an actual Tier 4-only competition category; Tier 3 and professional/continental teams are not eligible. Eligibility must be enforced at the database write boundary and in application preview/submit paths.
- Do not silently hide AMA events from other users; the calendar remains visible to all players.
- Existing categories remain unchanged for the professional 20 reserve copies.
- No race may be allocated more than 18 teams. Prefer 12–16 to keep the events manageable for amateur fields.
- Proposed AMA race funds range from $20,000 to $50,000, varied by format and route. One-day races generally $22,000–$30,000; multi-stage races generally $27,000–$50,000.
- The prize model must spread the majority of the fund beyond the top three: first/second/third share no more than 50% in aggregate, with meaningful allocations to the next top-20 finishers and separate climber/points classifications. Exact percentages require tested settlement rules and must sum to 100%.

## Remaining gates before this becomes a dated calendar

- Complete the 130 named race inventory, with real start/finish towns and a sourced route for each.
- Obtain GPX or authoritative roadbook for every stage; derive distance, total ascent and sprint/KOM kilometre points from the source rather than guessing.
- Reconcile contradictory source distances/elevation before accepting a route.
- Run city/route-level climate checks for each proposed date, including route altitude, wind and rainfall.
- Assign the 50 AMA and 20 professional reserve copies to dates without changing the source reserve pool.
- Confirm date spacing, travel feasibility, existing calendar conflicts, and that every month has six-continent AMA coverage.
- Run full production-schema validation of category eligibility, race registration, race scoring, prize settlement, finance ledger and calendar UI against the isolated development branch.
- Do not merge, publish, activate the AMA category or deploy until the complete manifest and integration tests are approved.

## Current safety status

This document only records a monthly allocation baseline. It does not create race records, stage records, dates, prize funds, registration windows or visibility changes in production.