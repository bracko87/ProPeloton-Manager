# Final startlist verification after rider transfers — review
Incident: Volta a la Comunitat Valenciana Classic, Season 1, Feb 5.
Petar Maric transferred from Cycling Unicaja to Mellotron-Hammond Organs before the deadline. The old participant snapshot retained him and the buyer's automatic lineup attempted to insert the same race/rider twice. Recovery removed the conflicting buyer selection; the permanent rule must instead validate the seller's lineup before locking.

## Required sporting behavior
- Validate current rider-to-participating-squad membership for each registered team before the final startlist lock, using completed transfer evidence and the exact game clock.
- For a sold rider in a previously established lineup, remove only that rider from the seller's lineup and dependent rider-specific planning data. Existing valid riders and their tactics remain unchanged.
- At the final lock, keep the seller when its remaining valid registered rider count is at least the race-specific minimum. Do not select extra riders for that seller merely to avoid this transfer-specific minimum rule.
- If below the minimum, remove that seller from the sporting startlist, mark the entry missed_startlist, and remove stale participant rows; use the approved penalty and existing asset/supply/finance cleanup policy. Do not relabel an already calculated result.
- Once the seller's stale registration is removed, allow the buyer's normal valid selection if that buyer is accepted and the rider meets the usual eligibility and deadline rules.
- As a second defense, the automatic lineup candidate query must reject any rider already registered for a different squad in the same race. Never violate the unique race/rider index, and don't silently steal a valid locked snapshot.
- Run the verification before automatic finalization/participant sync, then gate the race engine on verified roster consistency. Make this idempotent and coordinate locking with the deadline scheduler and transfers.

## Implementation candidate after follow-up
- Five in-game minutes before the effective team composition/startlist lock: preflight preview, via a separate one-real-minute cron candidate.
- At the exact lock: run the reconciliation before the existing automatic selection processor. Repeat for uncalculated first-stage races if a later roster change appears; do not touch an already calculated or snapshotted roster. The readiness gate rejects unresolved confirmed ownership conflicts before engine handoff.
- Transferred riders and unattached/released riders are handled; same-organization movements are not automatically treated as an external sale.
- Missed-startlist sporting status and notification are applied without a new cash or commitment penalty pending explicit policy confirmation. Normal incurred preparation costs remain unchanged. Other saved tactics are preserved.
- Candidate: runtime-prelock-transfer-startlist-candidate.sql and prelock-transfer-startlist-cron-candidate.sql. Disposable test: fixture-prelock-transfer-startlist.sql. Production-schema rollback rehearsal passed on Tour de Langkawi (2 sellers) and Muscat Road Classic (2 sellers); all five stale roster rows were removed in the rehearsal, all four sellers retained, captain consistency verified, then rollback verified. The authorized production migration 20261228093035 was applied and the every-minute cron job 374 is active. The first manual live scan succeeded; no lock was yet due. The next live lock must be observed separately. No extra missed-startlist cash/commitment penalty was enabled.

## Review/testing
The SQL audit candidate is read-only and deliberately does not install a trigger, alter a roster, charge a fine, or change the existing production deadline policy. It identifies seller snapshots and predicts threshold outcomes. Its output is a diagnostic, not authorization to mutate a locked lineup.

Required integration cases: 7→6 with minimum 6; 6→5 with minimum 6; multiple transferred riders; transfer away and back; buyer not registered; developing-squad ownership; pre-/post-lock boundaries; seller and buyer both human, AI seller, AI buyer; completed race and calculation already underway unchanged; repeat idempotence; captain re-finalization; saved tactics preserved; normal finance/resource accounting and allowed penalty exactly once; concurrent transfer vs lock; no eligible rider duplication; engine readiness and healthy publication. The scheduled workflow covered threshold, submitted-plan tactics, vehicle release, unattached rider, idempotency, and protection of a previously calculated race. The remaining matrix is for broader follow-up regression coverage.
