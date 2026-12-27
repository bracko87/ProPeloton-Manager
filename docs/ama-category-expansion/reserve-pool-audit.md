# Reserve pool audit — live read-only Supabase snapshot

Audit date: 2026-12-27  
Source: production Supabase read-only queries against `public.race_reserve_pool`, `public.races` and `public.race_stages`.

## Confirmed counts

| Check | Result |
|---|---:|
| Active, unpublished reserve templates | 70 |
| Existing 1.2 one-day templates | 51 |
| Existing 2.1 stage-race templates | 4 |
| Existing 2.2 stage-race templates | 15 |
| Templates with 1–5 stages | 67 |
| Templates exceeding 5 stages | 3 |
| One-day templates with no KOM markers | 24 |
| Templates marked for national-association use | 25 |
| Templates marked for national-championship use | 62 |

The 24 no-KOM one-day templates include both ordinary road races and short time trials. They must be assessed by `profile_type`, distance, route and finish format; absence of a KOM is not itself a defect. Flat road races can legitimately have no KOM. Do not invent climbs.

## Three stage races outside AMA stage-count limit

| Reserve race | Country | Existing class | Stages | Total distance | Total ascent |
|---|---|---:|---:|---:|---:|
| Tour of India | IN | 2.1 | 7 | 769.2 km | 9,874 m |
| Tour of Nigeria | NG | 2.1 | 6 | 795.7 km | 7,250 m |
| Tour of Peru | PE | 2.2 | 7 | 910.4 km | 9,840 m |

Keep these reserve templates in their existing categories unless a separately validated 2–5-stage redesign is made. Do not truncate their stages or mutate the source template.

## Reserve race inventory (1.2 one-day templates)

The following 1.2 reserve templates were returned by the live audit. Country codes are ISO alpha-2.

| Country | Race template | Current difficulty |
|---|---|---|
| AD | Andorra Valleys Classic | hard |
| BI | Burundi Highlands Classic | hard |
| BO | Santa Cruz Norte Chrono | moderate |
| BS | Nassau Coastal Time Trial | moderate |
| BT | Dochula Highlands Classic | hard |
| CD | Bas-Congo Plains Classic | moderate |
| CD | Kinshasa River Team Chrono | moderate |
| CD | Kivu Highlands Classic | hard |
| CF | Bangui River Team Chrono | moderate |
| CF | Boali Falls Classic | moderate |
| CF | Bouar Highlands Classic | hard |
| CG | Grand Prix de Brazzaville | moderate |
| DM | Morne Trois Pitons Challenge | hard |
| DM | Roseau Coast Team Chrono | moderate |
| DM | Waitukubuli West Coast Classic | moderate |
| ER | Grand Prix of Asmara | hard |
| GM | Grand Prix of The Gambia | moderate |
| GN | Basse-Guinée Classic | moderate |
| GN | Conakry–Coyah Team Chrono | moderate |
| GN | Fouta Djallon Challenge | hard |
| GW | Guinea-Bissau Independence Classic | moderate |
| HT | Artibonite Coast Classic | moderate |
| HT | Kenscoff Highlands Classic | hard |
| HT | Port-au-Prince Team Chrono | moderate |
| KH | Bokor Highlands Classic | hard |
| KH | Phnom Penh Mekong Team Chrono | moderate |
| KH | Tonlé Sap Plains Classic | moderate |
| LB | Grand Prix of Mount Lebanon | hard |
| LI | Grand Prix Vaduz | hard |
| LR | Liberia Classic | moderate |
| LS | Maseru Highlands Classic | hard |
| LY | Grand Prix of Tripolitania | moderate |
| MM | Naypyidaw Grand Prix | moderate |
| MN | Ulaanbaatar Steppe Classic | hard |
| MR | Grand Prix de Nouakchott | moderate |
| NE | Grand Prix de Niamey | moderate |
| NP | Kathmandu Valley Classic | hard |
| PG | Grand Prix Papua New Guinea | hard |
| SD | Khartoum–Wad Madani Classic | moderate |
| SL | Sierra Leone Classic | moderate |
| SM | Grand Prix of San Marino | hard |
| SS | South Sudan Classic | moderate |
| SY | Tour of Syria | moderate |
| SZ | Eswatini Highlands Classic | hard |
| TG | Togo Classic | moderate |
| TJ | Grand Prix of Tajikistan | hard |
| TO | Kingdom of Tonga Classic | moderate |
| TT | Trinidad & Tobago Classic | moderate |
| UG | Tour of Uganda | moderate |
| VU | Vanuatu Island Classic | moderate |
| WS | Samoa Island Classic | hard |

The live query confirms 51 one-day templates. The names shown above are a 50-row partial transcription of the live query output; one row is intentionally not inferred from a truncated tool response. Before final classification, export and reconcile the complete 51-row list directly from the reserve table.

## Stage-race reserve templates

There are 19 stage-race reserves in total: 4 currently 2.1 and 15 currently 2.2. All 19 are within the 1–5 stage limit except the three named above. They are candidates for professional-category retention or, only after individual review, a reclassification to AMA if their stage count, route, climate, intended-use and field suitability support it.

## Intended-use overlap — preserve all existing consumers

- 62 templates include `national_championship`.
- 25 templates include `national_association`.
- Intended-use arrays overlap. These are not exclusive labels and must not be interpreted as permission to remove a template from a national competition.
- Calendar expansion must create independent scheduled copies referencing the source template ID. Never set the source reserve row public, change its active flag, alter intended-use tags, or rewrite its source race/stage records.

## Provisional allocation rule

The earlier 50 AMA / 20 professional estimate is superseded. The format-based proposal is 51 AMA one-day copies + 19 professional stage-tour copies (4 existing 2.1 and 15 existing 2.2). This preserves all 19 existing stage-race categories and avoids arbitrarily selecting one of the 51 one-day races to remain professional. Final classification still requires route profile, weather window, TT scoring, actual national use and proposed calendar slot review. See reserve-classification-proposal.md.

## No production changes

This audit is read-only. No reserve source row, race, stage, calendar record, category, prize, or registration data was changed.
