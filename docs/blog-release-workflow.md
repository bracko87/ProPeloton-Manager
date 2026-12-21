# Blog release workflow

A release is a distinct approved user-facing update, not a Git commit. Launch is 1.0.0. The approved retrospective baseline is 63 (1.3.3). The next release is 64 (1.3.4).

## Initial setup
On an isolated test database, execute these scripts in order:
1. scripts/sql/blog-read-tracking.sql
2. scripts/sql/blog-historical-entries.sql
3. scripts/sql/blog-translations.sql
4. scripts/sql/blog-historical-translations.sql
5. scripts/sql/blog-publish-release.sql

Run node scripts/test-release-ledger.mjs and npm run build. Verify two users have independent read states, Inbox remains unchanged, and the menu sum is correct. Verify anonymous access is denied and authenticated users cannot publish. Verify all supported locales.

## Production
Only after explicit approval, apply the initial SQL scripts in the same order, merge the tested branch, deploy and verify the frontend. Then execute scripts/sql/blog-release-1.3.4.sql. Do not execute it before deployment. Check the latest entry and both version displays.

## Subsequent releases
After each approved deployment, the database administrator calls public.ppm_blog_publish_release_v1 with the expected previous update number and approved title/body. Include localized content in the same transaction. The function locks the ledger and rejects a stale expected number. Do not grant execution to player roles. No release is published for intermediate commits, failed deployments, or unpublished work.

This is a deliberately controlled manual publication gate, not a Netlify webhook. Version arithmetic and display are automatic after publication.
