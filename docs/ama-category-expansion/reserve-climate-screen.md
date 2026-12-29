# Reserve-country climate screening — live Supabase snapshot

Audit date: 2026-12-27  
Source: read-only query of `public.country_weather_weekly_normals` joined to the 70 active, unpublished reserve templates.

## Scope and method

- The reserve pool has 70 templates across 56 unique country codes.
- Weekly country-level normal rows were grouped into calendar months using week-of-year mapping.
- A month was marked **temperature/snow screen-pass** only when all mapped weekly rows in that month had mean temperature 15–40°C and reported mean snowfall of zero, with at least four weekly rows.
- This is a coarse country-level screening aid only. It is not a route-specific approval. It does not account for altitude, microclimate, hourly heat, route exposure, precipitation intensity, road conditions, local safety, event logistics or the exact date's forecast.
- Precipitation and wind were retained for manual review; passing the temperature/snow rule does not mean the month is race-safe.

## Summary

| Measure | Result |
|---|---:|
| Reserve countries | 56 |
| Countries with all 12 months passing the basic temperature/snow screen | 36 |
| Countries with only 1–5 passing months | 5 |
| Countries with no eligible month / no usable climate data | 4 |
| No passing month in Season 1 (Jul–Dec) | 4 |
| No passing month in Season 2 (Jan–Jun) | 4 |

### Country codes needing climate data or location-level review before scheduling

- **AS** — American Samoa: no country weather-normal rows.
- **ER** — Eritrea: no country weather-normal rows.
- **TJ** — Tajikistan: weekly normals exist, but only two weeks pass the basic temperature/no-snow rule; no month has four passing weeks.
- **VU** — Vanuatu: no country weather-normal rows.

Do not schedule reserve races in these countries based on this dataset. Obtain a reliable city/route-level weather source or select another route/country.

## Examples of useful season windows from the screen

These are only country-level candidates; rainfall and route elevation still need review.

- **Andorra (AD):** June–August pass; September mean falls below 15°C.
- **Bolivia (BO):** January–April and September–December pass; May–August are too cool at the country-level station profile.
- **Bhutan (BT):** April–October pass, but June–August have substantial weekly precipitation; route altitude and monsoon exposure require careful screening.
- **Kuwait (KW):** only 39 of 53 weeks pass; the 14 hottest weeks exceed 40°C. Avoid hot-season scheduling.
- **Lesotho (LS), Mongolia (MN), Kyrgyzstan (KG), Liechtenstein (LI), Tajikistan (TJ), Turkmenistan (TM), Uzbekistan (UZ):** cold/snow or high-altitude exposure means country averages are not sufficient. High passes and summit finishes need route-level temperature checks.
- **Bangladesh (BD), Guinea (GN), Guinea-Bissau (GW), Sierra Leone (SL), Papua New Guinea (PG), Samoa (WS):** the basic temperature screen passes broadly, but wet-season precipitation is significant in some months; do not infer dry/safe conditions from temperature alone.
- **Bahamas (BS), Dominica (DM), Tonga (TO), Trinidad and Tobago (TT):** country averages pass temperature/snow but wind is high in several months; tropical storm/hurricane season and route-level wind exposure must be checked separately.

## Data-quality note

The table contains 53 weekly rows for most countries. ISO week 53 and week-to-month boundary mapping need careful treatment for exact dates. Before final date allocation, use daily normals or date-specific local climate data for each route, and confirm the underlying climate station represents the route's actual elevation and geography.

## Calendar implications

- The 70 reserve templates must not be assigned dates solely from this screen.
- The 50/20 format-based proposal is 43 ordinary one-day road races + 7 suitable short stage tours to AMA, with 8 one-day ITT/TTT + 12 professional stage tours retained professionally. ER and VU are AMA candidates but must not be dated until route/city-level climate evidence is obtained; AS is professional reserve and also lacks country weather data.
- The 130 new AMA routes must use route/city-level climate review, not just country code.
- A race must satisfy the 15–40°C target at relevant route elevations and avoid meaningful snow risk. For multi-stage events, every stage date and route segment must be checked.
- The dataset is read-only. No reserve source row, race, stage or calendar entry was modified.
