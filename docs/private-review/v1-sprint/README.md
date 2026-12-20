# V1 sprint timing experiment

Independent of the mountain rebalance. No production imports, historical pins or deployment settings change. Node 24 and a full Git checkout containing the pinned objects are required. From the repository root, use a fresh output directory.

```sh
node docs/private-review/v1-sprint/prepare.mjs .v1-sprint-review
node docs/private-review/v1-sprint/check.mjs .v1-sprint-review
```

The generator creates standalone TypeScript variants and original copies for comparison. v1-sprint.patch shows the same changes against the original copies. Do not apply twice. The offline checks exercise command resolution and pre-sprint effort without remote imports. They do not execute the full race or deploy workers.

For sprint and final_sprint on non-flat roads, charge the existing stay_near_front effort before the final kilometre and remove the performance modifier from terrain selection. Charge only incremental sprint effort over that baseline. Keep sprint scoring at flat finishes. For incompatible finishes or earlier phases use stay_near_front with no terrain modifier. Preserve the saved plan. Flat road stages with flat finishes and non-road formats are unchanged.

Private testing on one mountain stage kept 28 on the winning time and the same podium on direct and Safe Resume. The unnormalized replay failed the same three breakaway checks before and after the patch. A separate local normalization passed on both. Both older fallback variants have different baseline sporting results from the primary paths. Do not use this experiment for live calculation. Before release, resolve strict replay continuity, verify actual deployed worker imports and any pilot overrides, test saved checkpoints and ensure future-only revision selection across retries. Never change a run already in progress.
