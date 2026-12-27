# Annual funding implementation review — test gate

## Progress in this revision

The implementation has been corrected against read-only production schema/function inspection. No production writes or deployments have been performed.

### Confirmed by read-only Supabase inspection
- Production current season is 1.
- `public.get_current_season_number()` exists.
- Tier enum values are exactly `worldteam`, `proteam`, `continental`, `amateur`.
- Treasury account exists as `system_code='TREASURY', currency='CASH', kind='main'`.
- Team cash accounts have a unique key on `(club_id,currency,kind)`.
- `finance.transactions` supports `type`, `metadata`, `idempotency_key`, with generated UUID primary key.
- `finance.entries` supports `transaction_id,account_id,amount,memo`.
- `finance.event_locks` has unique primary key `(event_type,club_id,ref_id)`.
- Ledger entry triggers update `account_balances` and mirror team balances to `clubs.cash_balance`.
- Current production has 616 non-deleted main clubs but no season ranking snapshots or transition runs yet.

### Corrected draft files
- `ledger-v2.sql`: uses verified treasury/account/transaction/entry/event-lock schema and generated transaction IDs; still requires isolated execution and fixture tests.
- `season-transition-wrapper-v2.sql`: invokes annual funding after the existing trusted post-transition competition reward application.
- `reward-preview-v2.sql`: removes legacy playoff promotion cash amounts so they are not paid in addition to the new promotion funding.
- `reward-transition-check-v2.sql`: updates the integrity check to require zero legacy playoff cash rows.
- `sponsor-main-growth-v2.sql`: applies compound 5% growth to main sponsor deal totals after the existing naming-rights premium, preserving the unscaled base amount so refreshes do not compound.
- `sponsor-technical-growth-v2.sql`: applies compound 5% growth to secondary and technical monetary offer generation; equipment discount percentages remain unchanged.
- `sponsor-secondary-growth-v2.sql`: season-scales the secondary guarantee bounds and preserves already-valid values on refresh.
- `policy-test.sql`: checks all 80 exact position bonuses, six promotion/relegation examples and Season 1 no-op.
- `annual-growth-regression.sql`: checks compound 5% growth values for Seasons 1–10.
- `local-implementation-smoke-v2.sql`: consolidated rollback-only SQL installation/test package for the local isolated DB.

The earlier unsafe draft files were deleted from the branch, including the draft that accidentally applied a 30% reduction.

## Remaining verification gates

1. Run `local-implementation-smoke-v2.sql` on local `ppm_v29_full_integration_test`. The previous local password attempt failed authentication; no changes occurred.
2. If DDL installation passes, seed a minimal fixture inside a rollback-only transaction and test actual ledger credits, promotion/relegation, repeat invocation, event locks, balances and financial history.
3. Test sponsor offer generation/finalization and repeated refresh for main, secondary and technical offers. Verify exactly one 5% compound increase per season and unchanged technical discount percentages.
4. Verify transition failure/retry behavior and that old playoff cash rewards are not duplicated.
5. Review the full migration diff, then open a PR for review.

## Safety status

- Policy arithmetic: previous rollback smoke test passed, but exact-value expanded test has not yet been executed.
- Corrected DDL bundle: committed, not yet executed.
- Payment ledger runtime: not yet tested.
- Sponsor generation runtime: not yet tested.
- Production: unchanged.
- No merge, deployment, or activation authorized/performed.

## Latest local verification

The user successfully executed `local-implementation-smoke-v2.sql` on PostgreSQL 17 in `ppm_v29_full_integration_test`. Results:
- 100 exact ranking checks, six movement checks and Season 1 no-op passed.
- Ten-season compound 5% sponsor growth passed.
- Funding policy, reward replacement and sponsor functions installed successfully in the transaction.
- Entire script ended with ROLLBACK; no local changes persisted.

## Next verification package

`local-ledger-payment-simulation.sql` (commit 699a8996) creates five synthetic teams in a rollback-only transaction, advances only the test database's game_state to Season 2, creates a fake completed transition on a temporary timeline, seeds the treasury account if absent, invokes the funding helper twice, and asserts:
- five exact team cash credits: $2,000,000; $1,800,000; $1,000,000; $900,000; $500,000;
- nine balanced ledger transactions and nine event locks;
- total treasury debit of $6,200,000;
- second invocation creates zero additional transactions or credits;
- final ROLLBACK removes all fixtures and transactions.

This simulation has been prepared but not yet executed. It is local-only and guarded to `ppm_v29_full_integration_test` on `127.0.0.1:55432`.

The production read-only inspection also confirmed the atomic season-transition persistence guard rejects finance writes only while the atomic guard is active. The annual funding helper is intended to run after the completed transition via the trusted post-transition wrapper; the local simulation tests this post-transition path with a completed fake run.
