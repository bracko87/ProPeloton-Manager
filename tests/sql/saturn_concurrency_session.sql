\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN IF current_database() <> 'guest_tier_concurrency_test' THEN RAISE EXCEPTION 'Wrong database'; END IF; END $$;
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}',true);
SELECT public.saturn_finalize_test_account_email_conversion_v1();
SELECT pg_sleep(:hold_seconds);
COMMIT;
