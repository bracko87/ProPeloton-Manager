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
