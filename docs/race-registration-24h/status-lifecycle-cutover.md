# Registration V2 status lifecycle cutover

Roadmap: 6246304c-b664-430b-aa77-ea513d56f19d. Separate from PR #364.

## Production read-only baseline
Game date 2000-02-05 07:04 UTC: 549 future V2 races (487 not open, 50 open, 12 closed); one unmarked special automatic-entry World Road Championship Grand Finale, excluded. Future V2 entries: 92 applied, 122 under_review, 240 accepted, 10 withdrawn. Recount at release; these are not fixed migration limits.

## Proposed contract
Under review is the sole ordinary V2 pending status. Preserve preliminary review metadata, scores, deadlines, ranking, acceptance and withdrawal history. No historical or special-competition rewrite. Existing applied entries are normalized only for eligible future V2 races, without invoking selection or notifications. Preserve final decisions. Do not remove legacy enum values until all historical readers are audited.

## Writer compatibility
Production apply_for_race_v1 writes applied and supports withdrawn/cancelled resubmission and idempotent success. submit_race_application_v1 enforces ownership, Saturn guard, UWT eligibility, exact V2 deadlines and late review; its core currently rejects all existing entries. Route V2 callers through the authoritative wrapper only after resolving duplicate response shape and withdrawal semantics. Preserve entry_id/entry_status compatibility for older callers, including actual late rejection. Never revive preliminary declines. Audit direct core grants and writers. Three automation functions check entry_status=applied: private.ppm_eight_auto_pursue_each_target_v1, private.ppm_process_six_auto_teams_v1, private.ppm_six_auto_pursue_one_target_v1. Verify their authentication context before routing.

## Release gates
1. Inventory source callers, triggers, constraints, grants and automation execution context.
2. Implement guarded compatibility changes on this branch, no production writes.
3. Test new/duplicate/withdrawn/declined applications, exact boundaries, UWT and ownership denial, special competitions, concurrency, late shortlist, notifications and automation response compatibility.
4. Dry-run normalization and verify counts, immutable fields and trigger side effects; use transactional guarded migration with rollback plan.
5. Verify frontend calendar, race detail, dashboard and translations; preserve historical readers.
6. Owner approval before merge and production release.
