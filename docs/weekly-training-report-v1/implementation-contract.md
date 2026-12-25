# Weekly training report v1

Free and Premium owners can read a compact report on their rider Training tab for the last completed in-game Monday–Sunday week. No Premium gate. No race, age or inactivity contributions. No exact fractional amounts in the public report. Label positive credited fractions as training progress, not whole skill increases.

## Backend
Reuse weekly processing; capture actual positive bank deltas around each regular/camp apply_focus_progress call, excluding off-focus decay and race processing. Preserve existing calculation and transaction semantics. Store only latest report per rider, with week bounds and ranked skill codes (ties deterministic), completed training days and camp days excluding missed sessions. No extra cron or historical replay. Owner-scoped read RPC; no direct client writes. Preserve existing function guards and ACLs. Verify actual deployed definitions against repository before patching: supplied production weekly function appears to lack later repository guards. Specialist focus fallback is separate regression, not part of this feature.

## Acceptance
Local isolated database only: compare identical fixture progression before/after; mixed race/training and race-only; zero headroom; missed camp; no training; repeated week; rollback; unauthorized and anonymous reads; Free and Premium owner reads; Monday rollover; UI loading/empty/error. No production migration or main merge until tests pass and release approval.
