# Annual funding implementation review — do not deploy yet

## Current gate

The policy calculator passed the local rollback-only test (100 ranking positions, six movement examples, Season 1 protection). This does **not** validate the payment function, transition integration, or sponsorship changes.

Local PostgreSQL authentication failed on the latest inspection attempts. No database changes were made by those failed connections.

## Confirmed blockers

1. `ledger.sql` is not safe to execute yet:
   - It assumes a treasury row with `system_code='TREASURY'`, `currency='CASH'`, `kind='main'`; this account convention has not been verified.
   - It assumes account insert columns and an `ON CONFLICT(club_id,currency,kind)` constraint which have not been verified against the actual schema.
   - It assumes `finance.transactions` supports the supplied `type`, `metadata`, and `idempotency_key` insert shape.
   - It assumes `finance.entries` supports `account_id, amount, memo`.
   - It assumes event-lock columns and semantics.
   - It queries transition table columns/status values that have not been verified.
   - It selects teams using `clubs.is_active` and `clubs.club_type`; verify these columns and the intended eligibility rule.
   - The idempotency reference currently uses one hash for every payment category; event_type separation may make this unique, but must be confirmed against the real constraints.
   - The source snapshot tier and current club tier are not yet proven to be normalized to the exact calculator values.

2. `integration-draft.sql` must not be applied:
   - Its main-sponsor override applies an extra 0.70 factor, which is not part of the approved policy and risks an unintended 30% reduction.
   - Its transition wrapper calls the annual ledger helper, but the helper's schema and transition prerequisites are unverified.
   - Disabling old playoff promotion cash must be reconciled with the actual reward grant lifecycle, previews, history, and coin rewards before replacement.

3. Sponsorship drafts need redesign:
   - The approved change is a 5% compound increase in sponsor monetary deal values per season, not a 30% reduction or a change to the sponsor economic model.
   - The main sponsor finalization function already has a v5 total-split model. Do not layer another 0.70 reduction on top.
   - The actual offer generator contains hard-coded random monetary ranges for main, secondary, and technical offers. These are the correct candidate inputs for a season multiplier, subject to tracing downstream guards/finalizers.
   - Technical equipment discount percentages must remain unchanged.
   - Secondary sponsor guard currently delegates to its existing range helper. Any season-adjusted bounds must preserve that helper's behavior and must not randomly re-roll already valid offers on unrelated updates.

## Correct next steps

1. Obtain a successful read-only connection to the populated isolated PostgreSQL 17 database, then inspect exact DDL, indexes, triggers, ledger helper functions, transition run statuses, and the real treasury/account rows.
2. Correct the annual payment implementation to use the verified ledger API and verified event-lock/idempotency mechanism. Do not manually insert ledger entries until its exact contract is known.
3. Build fixtures in a transaction on the isolated DB only; test one team per tier, promoted/relegated/mid-table cases, exact balances, transaction history, retries, rollback, and season 1 no-op.
4. Redesign sponsorship multiplier at the canonical offer-generation/finalization point so it is applied exactly once: `base_amount * 1.05^(season_number - 1)`. Keep technical discounts unchanged and test refresh/repricing idempotency.
5. Update season-transition preview/integrity checks and financial history labels; then run the full transition simulation.
6. Only after all checks pass, open a PR for review. Do not merge, deploy, or activate without separate approval.

## Status

- Policy calculator: draft committed; local rollback smoke test passed.
- Ledger payment helper: unverified draft; **not executable**.
- Transition integration: unverified draft; **not executable**.
- Sponsorship changes: draft needs redesign; **not executable**.
- Production: unchanged.
