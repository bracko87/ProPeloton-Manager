\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs WHERE is_ai IS NOT TRUE) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
UPDATE public.clubs SET club_tier='worldteam',world_tier=1,tier2_division=NULL,tier3_division=NULL,amateur_division=NULL WHERE id='20000000-0000-4000-8000-000000000003';
-- Synthetic account and original amateur club, using real application triggers.
INSERT INTO auth.users(id,email,is_anonymous,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('10000000-0000-4000-8000-000000000001','saturn-fixture@example.invalid',true,'{}','{}',now(),now());
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}',true);
INSERT INTO public.profiles (id,username,email,has_created_club) VALUES ('10000000-0000-4000-8000-000000000001','saturnfixture','saturn-fixture@example.invalid',false);
INSERT INTO private.saturn_approved_testers_v1(user_id,approval_expires_at)
VALUES ('10000000-0000-4000-8000-000000000001',now()+interval '1 day') ON CONFLICT DO NOTHING;
-- Report fixture prerequisites rather than bypassing production guards.
SELECT public.safe_get_amateur_division_for_country('DE') AS region;
SELECT public.saturn_create_test_club_v1('saturnfixture','Saturn Fixture','DE','#112233','#ffffff');
SELECT id,club_tier,cash_balance FROM public.clubs WHERE owner_user_id=auth.uid();
SELECT public.sponsor_generate_offers_core_v1((SELECT id FROM public.clubs WHERE owner_user_id=auth.uid()),true);
SELECT public.sponsor_sign_offer((SELECT id FROM public.club_sponsor_offers WHERE club_id=(SELECT id FROM public.clubs WHERE owner_user_id=auth.uid()) AND sponsor_kind='secondary' AND status='offered' ORDER BY id LIMIT 1));
CREATE TEMP TABLE signed_snapshot ON COMMIT DROP AS SELECT to_jsonb(s) AS snapshot FROM public.club_sponsors s WHERE club_id=(SELECT id FROM public.clubs WHERE owner_user_id=auth.uid());
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now(),encrypted_password='synthetic-test-only' WHERE id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
DO $test$ BEGIN
IF NOT EXISTS(SELECT 1 FROM signed_snapshot) OR EXISTS(SELECT snapshot FROM signed_snapshot EXCEPT SELECT to_jsonb(s) FROM public.club_sponsors s WHERE club_id=(SELECT id FROM public.clubs WHERE owner_user_id=auth.uid())) THEN RAISE EXCEPTION 'Signed sponsor changed or missing'; END IF;
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE user_id=auth.uid() AND status='applied') THEN RAISE EXCEPTION 'Benefits incomplete'; END IF;
RAISE NOTICE 'PASS: signed sponsor preserved';
END $test$;
ROLLBACK;
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs WHERE is_ai IS NOT TRUE) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
UPDATE public.clubs SET club_tier='worldteam',world_tier=1,tier2_division=NULL,tier3_division=NULL,amateur_division=NULL WHERE id='20000000-0000-4000-8000-000000000003';
-- Synthetic account and original amateur club, using real application triggers.
INSERT INTO auth.users(id,email,is_anonymous,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('10000000-0000-4000-8000-000000000001','saturn-fixture@example.invalid',true,'{}','{}',now(),now());
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}',true);
INSERT INTO public.profiles (id,username,email,has_created_club) VALUES ('10000000-0000-4000-8000-000000000001','saturnfixture','saturn-fixture@example.invalid',false);
INSERT INTO private.saturn_approved_testers_v1(user_id,approval_expires_at)
VALUES ('10000000-0000-4000-8000-000000000001',now()+interval '1 day') ON CONFLICT DO NOTHING;
-- Report fixture prerequisites rather than bypassing production guards.
SELECT public.safe_get_amateur_division_for_country('DE') AS region;
SELECT public.saturn_create_test_club_v1('saturnfixture','Saturn Fixture','DE','#112233','#ffffff');
SELECT id,club_tier,cash_balance FROM public.clubs WHERE owner_user_id=auth.uid();
SELECT public.sponsor_generate_offers_core_v1((SELECT id FROM public.clubs WHERE owner_user_id=auth.uid()),true);
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now() WHERE id=auth.uid();
INSERT INTO auth.identities(provider_id,user_id,identity_data,provider) VALUES ('saturn-synthetic-google',auth.uid(),jsonb_build_object('sub','saturn-synthetic-google','email','saturn-fixture@example.invalid'),'google');
SELECT public.saturn_finalize_test_account_google_conversion_v1();
SELECT public.saturn_finalize_test_account_google_conversion_v1();
DO $test$ BEGIN
IF NOT EXISTS(SELECT 1 FROM public.clubs WHERE owner_user_id=auth.uid() AND club_tier='worldteam' AND cash_balance=2500000) OR NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE user_id=auth.uid() AND status='applied') THEN RAISE EXCEPTION 'Google conversion failed'; END IF;
RAISE NOTICE 'PASS: Google conversion and repeat';
END $test$;
ROLLBACK;
\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs WHERE is_ai IS NOT TRUE) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
UPDATE public.clubs SET club_tier='worldteam',world_tier=1,tier2_division=NULL,tier3_division=NULL,amateur_division=NULL WHERE id='20000000-0000-4000-8000-000000000003';
-- Synthetic account and original amateur club, using real application triggers.
INSERT INTO auth.users(id,email,is_anonymous,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('10000000-0000-4000-8000-000000000001','saturn-fixture@example.invalid',true,'{}','{}',now(),now());
SELECT set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}',true);
INSERT INTO public.profiles (id,username,email,has_created_club) VALUES ('10000000-0000-4000-8000-000000000001','saturnfixture','saturn-fixture@example.invalid',false);
INSERT INTO private.saturn_approved_testers_v1(user_id,approval_expires_at)
VALUES ('10000000-0000-4000-8000-000000000001',now()+interval '1 day') ON CONFLICT DO NOTHING;
-- Report fixture prerequisites rather than bypassing production guards.
SELECT public.safe_get_amateur_division_for_country('DE') AS region;
SELECT public.saturn_create_test_club_v1('saturnfixture','Saturn Fixture','DE','#112233','#ffffff');
SELECT id,club_tier,cash_balance FROM public.clubs WHERE owner_user_id=auth.uid();
SELECT public.sponsor_generate_offers_core_v1((SELECT id FROM public.clubs WHERE owner_user_id=auth.uid()),true);
CREATE FUNCTION pg_temp.saturn_fail_offer() RETURNS trigger LANGUAGE plpgsql AS $fail$ BEGIN RAISE EXCEPTION 'Synthetic sponsor failure'; END $fail$;
CREATE TRIGGER saturn_test_fail_offer BEFORE INSERT ON public.club_sponsor_offers FOR EACH ROW EXECUTE FUNCTION pg_temp.saturn_fail_offer();
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now(),encrypted_password='synthetic-test-only' WHERE id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
DO $test$ BEGIN
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE user_id=auth.uid() AND status='sponsor_pending') OR NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_migration_jobs_v1 WHERE user_id=auth.uid() AND status='pending') THEN RAISE EXCEPTION 'Sponsor failure did not queue retry'; END IF;
END $test$;
CREATE TEMP TABLE retry_snapshot ON COMMIT DROP AS SELECT r.id,r.salary,r.market_value,r.overall FROM public.riders r JOIN public.club_riders cr ON cr.rider_id=r.id JOIN public.clubs c ON c.id=cr.club_id WHERE c.owner_user_id=auth.uid();
DROP TRIGGER saturn_test_fail_offer ON public.club_sponsor_offers;
UPDATE private.saturn_converted_team_migration_jobs_v1 SET next_attempt_at=now() WHERE user_id=auth.uid();
SELECT private.saturn_retry_pending_guest_tier_migrations_v1(1);
DO $test$ BEGIN
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_migration_jobs_v1 WHERE user_id=auth.uid() AND status='completed') OR NOT EXISTS(SELECT 1 FROM public.clubs WHERE owner_user_id=auth.uid() AND cash_balance=2500000) OR EXISTS(SELECT 1 FROM retry_snapshot s JOIN public.riders r ON r.id=s.id WHERE (s.salary,s.market_value,s.overall) IS DISTINCT FROM (r.salary,r.market_value,r.overall)) THEN RAISE EXCEPTION 'Retry failed or duplicated benefits'; END IF;
RAISE NOTICE 'PASS: sponsor failure recovery without duplicate benefits';
END $test$;
ROLLBACK;
