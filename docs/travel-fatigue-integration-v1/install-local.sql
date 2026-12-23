\set ON_ERROR_STOP on
-- Run only against an isolated disposable database with a fresh schema snapshot.
\ir 01-foundation.sql
\ir 02-fatigue-runtime.sql
\ir 03-deadlines-and-lodging.sql
\ir 04-manager-calendar-api.sql
\ir 05-reservation-window.sql
\ir 06-technical-delay.sql
\ir 07-overdue-future-bookings.sql
\ir 08-departure-readiness.sql
\ir 09-missed-departure-fallback.sql
\ir 10-travel-lock-safety.sql
DO $$ BEGIN IF (SELECT enabled FROM private.ppm_travel_engine_config_v1 WHERE singleton) IS DISTINCT FROM false THEN RAISE EXCEPTION 'Travel feature must remain disabled'; END IF; END $$;
SELECT 'TRAVEL INTEGRATION INSTALLED; FEATURE DISABLED' AS result;
