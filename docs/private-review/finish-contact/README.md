# Mountain finish contact review

Offline experiment against 442fe5f6. No changes to worker imports, routing, approved revisions, or production. Use a disposable checkout. Do not deploy the patched sources under an existing revision.

```sh
git apply --check docs/private-review/finish-contact/finish.patch
git apply docs/private-review/finish-contact/finish.patch
node docs/private-review/finish-contact/check-finish.mjs
```

Phase 3 derives an estimated gap from a position score. This patch revisits only the provisional 60-second exclusion when the rider physically reaches the winning group. A recorded contact loss requires a rejoin between loss and finish. The final sprint additionally checks the phase 5 front group. Existing disqualifications for actual drops, depleted energy and unavailable riders remain in place. No sprint weights or contact trajectories change.

The standalone checks exercise the helper in both patched sources. A separate private stage replay with simulated worker I/O restored eligibility for 14 riders, kept 21 on the winning time, and left the podium unchanged. Direct, Pass 2 and Safe Resume produced matching stage and point rows. This single stage cannot establish balance across mountain races. Before considering rollout, test more profiles and seeds, including late escapes and failed rejoins. Keep the candidate disabled.
