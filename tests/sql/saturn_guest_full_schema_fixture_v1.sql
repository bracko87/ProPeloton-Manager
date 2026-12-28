\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
-- Synthetic account and original amateur club, using real application triggers.
INSERT INTO auth.users(id,email,is_anonymous,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('10000000-0000-4000-8000-000000000001','saturn-fixture@example.invalid',true,'{}','{}',now(),now());
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}',true);
INSERT INTO private.saturn_approved_testers_v1(user_id,approval_expires_at)
VALUES ('10000000-0000-4000-8000-000000000001',now()+interval '1 day') ON CONFLICT DO NOTHING;
-- Report fixture prerequisites rather than bypassing production guards.
SELECT public.safe_get_amateur_division_for_country('DE') AS region;
SELECT public.saturn_create_test_club_v1('saturnfixture','Saturn Fixture','DE','#112233','#ffffff');
SELECT id,club_tier,cash_balance FROM public.clubs WHERE owner_user_id=auth.uid();
ROLLBACK;
