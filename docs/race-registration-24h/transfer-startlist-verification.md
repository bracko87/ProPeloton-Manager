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

## Policy questions pending
1. Is a seller removed due to its own transfer charged the existing official missed-startlist fine and commitment penalty, or does it only receive the sporting status?
2. Do transfers after the existing team-composition lock leave the locked roster protected, or is a second ownership verification required before race start?

## Review/testing
The SQL audit candidate is read-only and deliberately does not install a trigger, alter a roster, charge a fine, or change the existing production deadline policy. It identifies seller snapshots and predicts threshold outcomes. Its output is a diagnostic, not authorization to mutate a locked lineup.

Required integration cases: 7→6 with minimum 6; 6→5 with minimum 6; multiple transferred riders; transfer away and back; buyer not registered; developing-squad ownership; pre-/post-lock boundaries; seller and buyer both human, AI seller, AI buyer; completed race and calculation already underway unchanged; repeat idempotence; captain re-finalization; saved tactics preserved; normal finance/resource accounting and allowed penalty exactly once; concurrent transfer vs lock; no eligible rider duplication; engine readiness and healthy publication. Run on disposable PostgreSQL first. No production deployment until verified and approved.
