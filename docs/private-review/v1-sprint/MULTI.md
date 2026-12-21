# Matched V1 stage benchmark

Run from the root of a full checkout with Git and Node 24. This uses the A and G
Safe Resume engines from the sprint experiment. It makes no remote requests.
No deployment or database connection is required. Keep private data outside Git.

## Inputs

Use a private directory containing manifest.json and 01.json through 20.json.
The manifest is an array of objects with key (two-digit string) and sha256
(digest of the corresponding file). Each file holds the completed run ID in
run, stage ID in id, race name in race, stage number in num, catalog finish
in catalog, original input_snapshot_json in src, the frozen specialization
lookup in roles (rider ID to specialty), and official triples of rider ID,
rank and gap seconds in official. Keep a single version of roles per rider.
Role labels are current roster data. Historical roleSnapshot sometimes
contains a registration flag or a different role.

The launcher verifies the files, rider IDs, unique stages, unique runs and seeds.
Each engine independently reconstructs the calculation input using Phase 9.
Seed zero is the saved seed. Seeds 1–99 use the same suffix convention as
the Coffee experiment. Stages run independently with their original starting
fatigue and preparation. No simulated result feeds into a later stage.

## Windows CMD

If .v1-sprint-review already exists from the V1 sprint check, skip preparation.
Otherwise run this once from the test checkout.

```bat
node docs/private-review/v1-sprint/prepare.mjs .v1-sprint-review
```

With the private directory in C:\PrivateRaceTests\V1-Multi, run the comparison.

```bat
node docs/private-review/v1-sprint/multi.mjs "C:\PrivateRaceTests\V1-Multi" .v1-sprint-review 100 4
```

The last two arguments are the seed count per stage and number of workers.
Use 1–100 seeds and 1–8 workers. Increase from a small count to 100 or
rerun after an interruption. Only missing or errored pairs are scheduled.
Run one invocation at a time in each data directory. No generated files need
to be committed. A new run directory is chosen when inputs or the tested
engine and simulation code change.

## Interpretation

- validation.csv compares seed zero with the stored official result. A catalog
  mismatch is flagged. The saved race input controls the engine.
- stages.csv separates winners by specialty, unique riders, concentration,
  gaps and net energy used. Front size counts membership in the first physical
  group before incidents. Zero gap counts finishers on the winner's time
  after incidents. Energy is the mean start minus finish-context energy for
  finishers, before incident adjustments. Time gaps are in seconds.
- riders.csv contains rider IDs and stage-specific wins for each sample.
  The denominator is paired simulations with this rider on the roster,
  including any non-finish. Unranked riders are excluded from mean rank.
- seeds.csv includes the outcome and replay diagnostics for each run.

Use matched_raw for seeds with synchronized raw replays on both engines.
matched_step9 is an independent check after replay normalization.
both_completed includes unsynchronized outputs for diagnosis. exact_and_raw
also requires exact seed-zero A rank and gap agreement and matching catalog
finish. These are overlapping samples. Do not add them together.
An empty sample gives no evidence about the winner. Engine exceptions are
recorded in seeds.csv and cause a nonzero exit so they can be retried.
A flat stage with a summit finish and a mountain stage with an uphill finish
are separate controls. Neither counts as a mountain summit stage.

## Version H

Run docs\private-review\v1-sprint\run-h.cmd from the same test checkout.
Keep the original private directory, including runs-91a889b96b09. The launcher
uses the original A/G results where the input, engine, driver and seed checks
match. It prints the remaining count for each engine. With a complete previous
run, expect A 0, G 0 and H 2000 before the first run. No production calls are made.
Results go into a new report directory. Rerun the same command after interruption.
The optional fifth argument AGH on multi.mjs enables all three variants. Without
it the two-engine comparison is preserved. Use only one launcher at a time.

H carries the existing G selection percentages into the final skill component
for road races on hilly and mountain terrain. A flat or reduced-group sprint
uses its blended skill term. Uphill and summit finishes use only the climbing
portion. This tests one additional application of the existing adjustment.
There is no new direct Leader penalty, forced winner, extra variability or
change to energy, physical groups, eligibility, incidents or replay checks.

For AGH, matched_raw requires all three raw replays to pass. The denominator
may differ from the earlier two-engine report. Read the A and G columns from
the new report for a fair comparison. Exclude controls from summit totals.
Check exact_and_raw as a sensitivity analysis. Score changes can affect replay
validity. Inspect the error and issue columns in seeds.csv before judging H.

## Version I

From the same test checkout run docs\private-review\v1-sprint\run-i.cmd.
This selects AGHI with 100 seeds and four workers. Keep the complete original
directory including runs-68072559c68d. The launcher checks prior A/G/H engine
and driver revisions and matches run files by stage, variant and seed. On
a clean first launch with all earlier results present expect 0 remaining
for A, G and H and 2,000 for I. Missing or errored results will be recalculated.

The hilly road finish experiment replaces H's final skill percentages with
15% for all-rounders and 12% for climbers on flat or uphill finishes. Selection
is unchanged. Hilly flat finishes use 35% sprint, 30% climbing, 20% resistance
and 15% endurance as the sprint component. The separate uphill scoring
formula retains its skill mix. These parameters were explored using a small
pilot on these same stages. Test additional independent courses before release.

On flat roads with flat finishes, multiple interested automatic chase teams
and no active explicit chasers, participation rises with the square root of
the existing activity fraction. The start and end points remain fixed. Worker
eligibility, caps and available energy still constrain the chase. There is no
change to flat sprint scores. Compare front group sizes and replay failures
alongside wins. A small group at the finish alone does not establish a breakaway.

Use matched_raw across all four variants. Check preservation.json for differences
from H on mountain and control stages. The check compares all recorded simulation
fields except the variant label. A full run should check 1,000 such results.
Only the Safe Resume engine runs the race benchmark. The four source variants
are tested separately for the modified scoring and participation functions.
