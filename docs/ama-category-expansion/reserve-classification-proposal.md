# Reserve category classification proposal — format-based 50/20 split

Based on the live read-only audit of all 70 reserve templates, the recommended first-pass split is **50 AMA reserve-derived races and 20 professional reserve-derived races**.

This replaces the overly broad 51/19 proposal. The live stage-profile audit confirms that eight of the 51 one-day templates are ITT/TTT formats and should not be forced into the ordinary AMA road-race prize model.

## Verified structural split

| Existing structure | Current count | Proposed scheduled-copy category | Rationale |
|---|---:|---|---|
| Ordinary one-day road races | 43 | 1.AMA | Conventional road-race profile; includes climber, puncheur, all-rounder and sprinter profiles. |
| One-day ITT / TTT | 8 | Retain 1.2 | Six team time trials and two individual time trials; preserve specialist format and existing professional access. |
| Short stage tours suitable for AMA | 7 | 2.AMA | 2–4 stages, suitable road-race profiles and existing sprint/KOM structure. |
| Professional stage tours | 12 | Retain existing 2.1/2.2 | Includes existing ITT/TTT tour formats and longer/higher-level tours. |
| **Total** | **70** | **50 AMA + 20 professional** | Each scheduled race must be an independent copy; source reserve templates remain unchanged. |

## Verified one-day profile types

Live query against the 51 active, unpublished 1.2 reserve templates and their `race_stages.profile_type` values:

| Profile type | Count | Proposed treatment |
|---|---:|---|
| all_rounder | 8 | AMA |
| climber | 8 | AMA |
| puncheur | 12 | AMA |
| sprinter | 15 | AMA |
| team_time_trial | 6 | Retain 1.2 |
| time_trial | 2 | Retain 1.2 |
| **Total** | **51** | **43 AMA road races + 8 professional TT/TTT** |

The 43 road races include 16 with no KOM and 3 with no intermediate sprint. Preserve flat race profiles; do not invent climbs or intermediate sprints.

## Proposed AMA 2.AMA stage tours — 7

| Race | Country | Stages | Existing class |
|---|---|---:|---|
| Vuelta de Bolivia | BO | 2 | 2.2 |
| Bahamas Islands Tour | BS | 2 | 2.2 |
| Tour of Botswana | BW | 3 | 2.2 |
| Tour of Madagascar | MG | 3 | 2.2 |
| Pakistani Tour | PK | 4 | 2.2 |
| Tour of Turkmenistan | TM | 3 | 2.2 |
| Tour of Zimbabwe | ZW | 3 | 2.2 |

All seven are within the proposed 2–5 stage limit and have road-race profiles with climb/sprint opportunities in their current route records. Their routes, elevation, stage dates and climate still need individual verification.

## Professional reserve copies — 20

### One-day 1.2 ITT/TTT — 8

| Race | Country | Format |
|---|---|---|
| Santa Cruz Norte Chrono | BO | ITT |
| Nassau Coastal Time Trial | BS | ITT |
| Kinshasa River Team Chrono | CD | TTT |
| Bangui River Team Chrono | CF | TTT |
| Roseau Coast Team Chrono | DM | TTT |
| Conakry–Coyah Team Chrono | GN | TTT |
| Port-au-Prince Team Chrono | HT | TTT |
| Phnom Penh Mekong Team Chrono | KH | TTT |

### Professional stage tours — 12

| Race | Country | Stages | Existing class | Reason to retain |
|---|---|---:|---|---|
| Tour of Tutuila | AS | 3 | 2.2 | TTT stage profile |
| Tour of Bangladesh | BD | 5 | 2.2 | TTT stage profile |
| Tour of Cuba | CU | 5 | 2.2 | Retain established professional tour |
| Tour of Jordan | JO | 4 | 2.1 | Retain 2.1 category |
| Tour of Kyrgyzstan | KG | 4 | 2.2 | Retain established professional tour |
| Tour of India | IN | 7 | 2.1 | TTT profile and exceeds AMA stage cap |
| Tour of Kuwait | KW | 3 | 2.1 | ITT stage profile |
| Tour of Maldives | MV | 4 | 2.2 | Retain established professional tour |
| Tour of Nigeria | NG | 6 | 2.1 | Exceeds AMA stage cap |
| Tour of Peru | PE | 7 | 2.2 | ITT profile and exceeds AMA stage cap |
| Tour of Uzbekistan | UZ | 5 | 2.2 | Retain established professional tour |
| Tour of Yemen | YE | 2 | 2.2 | Retain established professional tour |

The three over-limit tours are Tour of India (7), Tour of Nigeria (6) and Tour of Peru (7). Do not truncate their stages or mutate the source template.

## Calendar impact

If approved after route/date validation:
- 50 AMA reserve-derived races + 130 new AMA races = **180 AMA races**.
- 20 professional reserve-derived races = **20 professional races**.
- Total = **200 races**.
- Season 1 July–December: 25 AMA reserve copies + 10 professional reserve copies + 65 new AMA races = 100.
- Season 2 January 5–June: 25 AMA reserve copies + 10 professional reserve copies + 65 new AMA races = 100.
- New 130 AMA races remain split 65 in each half-year.

## Climate and route restrictions

The country-level weekly weather-normal screen is only a first pass. The current live screen flags AS, ER, TJ and VU as having no complete eligible month under the coarse temperature/no-snow test (AS/ER/VU missing usable country weather rows; TJ has no full passing month). ER and VU are in the proposed AMA one-day list, so do not assign their reserve copies dates until city/route-level weather evidence is obtained. All route elevations and multi-stage stage dates require location-level validation.

The eight TT/TTT templates are not included in the AMA road-race pool because the AMA one-day prize model is currently based on road-race finish, mountain and points classifications. Revisit only if the product explicitly implements and tests an AMA TT/TTT scoring and prize model.

## Non-negotiable source preservation

- Keep all 70 source reserve rows active and unpublished.
- Preserve their intended-use tags, race/stage records, profile types, and existing categories.
- Create independent scheduled race copies; never publish or repurpose the source reserve rows.
- Do not truncate stage counts or fabricate route features.

## No production changes

This is a review proposal only. No production reserve row, race, stage, category, calendar entry, prize fund or visibility flag was changed.
