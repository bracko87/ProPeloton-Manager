# Corrected Version I release gates

Status: private review; NOT approved for deployment.

## Evidence
- 22 historical sporting cases passed; final compatibility classifications identical.
- 22 Phase 9 serialized checkpoint cases passed.
- Four worker type checks passed.
- Eight actual worker rejection cases passed.
- Tropicale actual worker steps 1–10 passed with mocked persistence, including chunked serialization and submission.
- Step 0, actual database persistence, encrypted and sharded reads remain unverified.
- Production inspection: disabled, original revision 3668d217266411773650bb36b0411d6e082e0520; 69 legacy and 8 original assignments at inspection.

## Release order
1. Capture current deployed sources and hashes for all four workers, and database routing definitions.
2. Select immutable corrected source revision and build all four workers from reviewed sources. Do not use the private test revision in production.
3. Validate step 0 and database persistence in isolation. Verify discovery RPC ACL and routing for legacy, original, corrected and invalid claims.
4. Obtain deployment approval. Confirm disabled control immediately before any write.
5. Install review-route-discovery.sql after review; verify service-role-only execution and unchanged existing routing.
6. Deploy safe-resume first, then pass1, pass2 and runner. Verify each deployed source and compatibility with legacy routing. Avoid changing active leases; defer if necessary.
7. Verify a new legacy execution and preserved existing assignments. Do not activate automatically.
8. Obtain separate activation approval; set corrected revision and future cutoff atomically. Monitor first new pinned run and its replay, persistence and sporting result.

## Rollback
Disable new Version I assignments immediately. Never rewrite historical pins or completed results. Keep corrected workers available for already-pinned corrected runs until drained or explicitly recovered. Before restoring original workers, confirm no corrected run needs them. Restore captured worker sources, verify legacy execution, then remove discovery RPC only after no deployed worker references it. Do not reset historical cutoff or revision blindly.

## Stop conditions
Unknown revision, checkpoint identity mismatch, failed replay validation, persistence failure, unexpected assignment, or worker source mismatch. Stop release and investigate; do not bypass validation.
