# Reserve category classification proposal

Based on the live read-only audit of all 70 reserve rows, the most natural first-pass split is **51 one-day reserves to AMA and 19 stage-race reserves retained in their existing 2.1/2.2 categories**.

This replaces the earlier assistant-generated 50 AMA / 20 professional estimate. That estimate was not derived from the actual source data.

## Proposed structural split

| Existing structure | Current count | Proposed scheduled-copy category | Rationale |
|---|---:|---|---|
| One-day 1.2 reserves | 51 | 1.AMA | All are one-day templates; AMA is intended to give Tier 4 teams more race opportunities. Includes TTs and flat races without KOM; their race format and no-KOM profile must be preserved. |
| Stage-race 2.1 reserves | 4 | Retain 2.1 | Existing higher-level stage-tour format; do not lower automatically. |
| Stage-race 2.2 reserves | 15 | Retain 2.2 | Existing lower-level stage-tour format; retain professional access and established stage structure. |
| **Total** | **70** | **51 AMA + 19 professional** | All reserve templates represented by independent scheduled copies. |

## Three over-limit stage tours

These remain professional-category reserve copies and are not eligible for AMA without a separate redesign:
- Tour of India — 2.1, 7 stages.
- Tour of Nigeria — 2.1, 6 stages.
- Tour of Peru — 2.2, 7 stages.

Their source templates must not be truncated or edited.

## One-day route format handling

- Preserve individual time-trial profiles as time trials; do not turn them into road races or add KOM points.
- Preserve flat road races without KOM; no fabricated climbs.
- Keep existing sprint points if the route supports them; verify all markers are within stage distance.
- Some reserve TTs are short (roughly 25–46 km); these are valid specialist one-day formats only if the existing game engine and AMA category rules support TT scoring and field eligibility. Confirm the race-format discriminator before scheduling.
- Existing one-day road routes should be reviewed for actual route realism, stage distance, elevation and monthly climate.

## Calendar impact

If approved after route/date validation:
- 51 AMA reserve-derived races + 130 new AMA races = **181 AMA races**.
- 19 professional reserve-derived stage tours = **19 professional races**.
- Total = **200 races**.
- New 130 AMA races remain split 65 in July–December Season 1 and 65 in January 5–June Season 2.
- Reserve-derived copies should be allocated by continent/month only after weather and national-event conflict checks. No reserve source row is made public.

## Why this is preferable to the earlier 50/20 draft

It follows the actual reserve structure without arbitrarily selecting one of the 51 one-day races to remain professional or downgrading an existing multi-stage tour. It also retains the existing 2.1/2.2 category identities for all 19 stage-race templates. The 51/19 split is a proposal, not a production decision; route, climate, TT scoring and national competition-use validation remain mandatory.

## No database changes

This is a proposal only. The live reserve rows remain active, unpublished and unchanged. Do not seed calendar copies or alter source categories until the full 70-row manifest has been reviewed and the route/date validation passes.
