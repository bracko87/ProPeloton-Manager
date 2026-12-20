# V1 terrain benchmark

Offline review only. No worker pins, database objects or published results are changed.
Use a full Git checkout with the pinned objects, Git on PATH and Node 24 with TypeScript stripping.
Run from the repository root. Keep the snapshots, role file and outputs outside version control.
The benchmark does not need credentials or a network connection.

## Windows CMD

Place coffee-stage4.json, coffee-stage4-calculation.json and coffee-stage4-roles.json in
C:\PrivateRaceTests. The last file is an array of objects with riderId and specialization.
Use the same frozen role lookup for every variant. Tactical assignments do not establish rider specialization.
The private historical test uses a current roster lookup, so it cannot establish historical specialties with certainty.

Skip the prepare command if the output folder already exists from the V1 sprint review.

```bat
node docs/private-review/v1-sprint/prepare.mjs .v1-sprint-review
node docs/private-review/v1-sprint/check.mjs .v1-sprint-review
node docs/private-review/v1-sprint/test-terrain.mjs .v1-sprint-review
node docs/private-review/v1-sprint/benchmark.mjs "C:\PrivateRaceTests" .v1-sprint-review 100 3 extra
```

The last arguments specify 1–100 seeds, 1–6 workers and the variant set.
Omit extra for A/B/C only. Use 1 seed for a smoke test, then increase to 100.
The same input and mode resume in the same private output directory. Use a fresh private
directory for an independent rerun. Keep the machine awake until summary.json is written.

## What changes

| Variant | Policy |
| --- | --- |
| A | Pinned V1 |
| B | Earlier sprint timing fix, retaining final sprint on flat finishes |
| C | B plus specialty and climbing adjustments to selection and sprint skill |
| D | C with the full mountain climb contact score scaled instead of its climbing component |
| E | C without the residual mountain sprint command |
| F | C with an experimental Safe Resume continuity check for front riders and subsequent attacks |
| G | C with stricter sprint eligibility and terrain-sensitive scoring on flat finishes |

C–G apply an experimental 5% sprint skill increase only to sprinters on flat road stages
with flat finishes. Hilly selection uses +3% for climbers and +4% for all-rounders.
Mountain selection starts at +7% for climbers, +3% for all-rounders with climbing at least
75 and −8% for sprinters. The skill thresholds and penalties are in terrain.ts. Only eligible
climbers and all-rounders gain positive mountain skill adjustments. These percentages
scale specific score terms. They do not set a rider's probability of winning.

G is an additional exploratory candidate. It limits sprint and sprint preparation commands,
lead-out scoring support and flat-finish role and sprint tactic bonuses to eligible sprinters.
On mountain and hilly road stages with flat finishes it replaces 50% and 25% respectively
of the sprint skill term with climbing. Existing general tactics, base skills and stage result
commands can still matter. There is no forced result or rank rewrite. G does not include F.
The coefficients are hypotheses for testing, not calibrated for release.

## Reading the results

The generator checks the four original blobs and the exact B transformations.
The tests exercise the specialty matrix and command and finish rules in all four variants.
The full race benchmark runs only the pinned Safe Resume path, using saved inputs, the
individual phase functions, point reconciliation and incidents. It does not simulate
database leases, deployment, actual worker time limits, publication or live retries.

Seed 0 uses the saved deterministic seed. Seeds 1–99 append |terrain-v1| and the index.
The report checks that seed hashes match across variants. Each JSON file contains final
classification after incidents, summit energy when recorded, finish-context energy and
replay checks before and after the offline copy of worker step 9. Missing energy means
no recorded value. Zero gap counts finishers on the winner's time, not physical group membership.

Use matchedRaw for comparisons across seeds with synchronized raw replays in every
variant. matchedNormalized is a separate comparison after step 9. The all section includes
invalid replays for diagnosis. Podiums count individual places. Review synchronization
failures and winner concentration before considering wider tests on additional stages.
Do not promote this experiment directly to production.
