# Offline tutorial acceptance preview

This development-only review surface is intentionally isolated from the normal ProPeloton Manager application entry point.

## Windows launch

Run `start-offline-tutorial-preview.cmd` from the repository root. It starts the preview on `http://127.0.0.1:4187/offline-tutorial-preview.html`.

The preview blocks Fetch, XHR, WebSocket and EventSource requests in the browser. It uses simulated dashboard placeholders, the real tutorial step definitions, the real tutorial overlay, the revised manual, and the isolated practice-race component. It does not authenticate and does not use the LIVE Supabase database.

Do not use this preview as proof of authenticated dashboard integration. That final walkthrough remains intentionally deferred until an isolated test database is available.
