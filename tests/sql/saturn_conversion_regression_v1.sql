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
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now(),encrypted_password='synthetic-test-only' WHERE id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
CREATE TEMP TABLE saturn_snapshot ON COMMIT DROP AS SELECT r.id,r.salary,r.market_value,r.overall FROM public.riders r JOIN public.club_riders cr ON cr.rider_id=r.id JOIN public.clubs c ON c.id=cr.club_id WHERE c.owner_user_id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
DO $assert$ DECLARE cid uuid; BEGIN
SELECT id INTO STRICT cid FROM public.clubs WHERE owner_user_id=auth.uid() AND club_tier='worldteam' AND cash_balance=2500000;
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE club_id=cid AND status='applied' AND cash_before=500000 AND cash_after=2500000 AND overall_after BETWEEN 72 AND 75) THEN RAISE EXCEPTION 'Audit mismatch'; END IF;
IF (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='main')<>15 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='secondary')<>7 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='technical')<>6 THEN RAISE EXCEPTION 'Sponsor count mismatch'; END IF;
IF EXISTS(SELECT 1 FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND metadata->>'club_tier' IS DISTINCT FROM 'worldteam') THEN RAISE EXCEPTION 'Stale sponsor offer'; END IF;
IF EXISTS(SELECT 1 FROM saturn_snapshot s JOIN public.riders r ON r.id=s.id WHERE (s.salary,s.market_value,s.overall) IS DISTINCT FROM (r.salary,r.market_value,r.overall)) THEN RAISE EXCEPTION 'Repeated conversion changed riders'; END IF;
IF EXISTS (SELECT 1 FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id JOIN public.clubs c ON c.id=cr.club_id JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (r.salary NOT BETWEEN (CASE WHEN r.role::text='Leader' THEN p.leader_salary_min ELSE p.normal_salary_min END) AND (CASE WHEN r.role::text='Leader' THEN p.leader_salary_max ELSE p.normal_salary_max END) OR NOT EXISTS (SELECT 1 FROM public.rider_contracts rc WHERE rc.rider_id=r.id AND rc.club_id=cid AND rc.status='active' AND rc.salary_weekly=r.salary))) THEN RAISE EXCEPTION 'Salary or contract mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.clubs c JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (SELECT sum(r.market_value) FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id WHERE cr.club_id=cid) BETWEEN p.squad_market_value_min AND p.squad_market_value_max) THEN RAISE EXCEPTION 'Squad market value mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.club_finance_summary f WHERE f.club_id=cid AND f.wage_total=(SELECT sum(rc.salary_weekly) FROM public.rider_contracts rc WHERE rc.club_id=cid AND rc.status='active')) THEN RAISE EXCEPTION 'Wage total mismatch'; END IF;
RAISE NOTICE 'PASS: worldteam audit, sponsor replacement and repeat conversion';
END $assert$;
SELECT count(*) AS riders,min(salary),max(salary),sum(market_value) AS squad_value FROM saturn_snapshot;
ROLLBACK;

BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs WHERE is_ai IS NOT TRUE) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
UPDATE public.clubs SET club_tier='proteam',world_tier=2,tier2_division='PRO_WEST',tier3_division=NULL,amateur_division=NULL WHERE id='20000000-0000-4000-8000-000000000004';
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
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now(),encrypted_password='synthetic-test-only' WHERE id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
CREATE TEMP TABLE saturn_snapshot ON COMMIT DROP AS SELECT r.id,r.salary,r.market_value,r.overall FROM public.riders r JOIN public.club_riders cr ON cr.rider_id=r.id JOIN public.clubs c ON c.id=cr.club_id WHERE c.owner_user_id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
DO $assert$ DECLARE cid uuid; BEGIN
SELECT id INTO STRICT cid FROM public.clubs WHERE owner_user_id=auth.uid() AND club_tier='proteam' AND cash_balance=1600000;
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE club_id=cid AND status='applied' AND cash_before=500000 AND cash_after=1600000 AND overall_after BETWEEN 64 AND 68) THEN RAISE EXCEPTION 'Audit mismatch'; END IF;
IF (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='main')<>10 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='secondary')<>7 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='technical')<>4 THEN RAISE EXCEPTION 'Sponsor count mismatch'; END IF;
IF EXISTS(SELECT 1 FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND metadata->>'club_tier' IS DISTINCT FROM 'proteam') THEN RAISE EXCEPTION 'Stale sponsor offer'; END IF;
IF EXISTS(SELECT 1 FROM saturn_snapshot s JOIN public.riders r ON r.id=s.id WHERE (s.salary,s.market_value,s.overall) IS DISTINCT FROM (r.salary,r.market_value,r.overall)) THEN RAISE EXCEPTION 'Repeated conversion changed riders'; END IF;
IF EXISTS (SELECT 1 FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id JOIN public.clubs c ON c.id=cr.club_id JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (r.salary NOT BETWEEN (CASE WHEN r.role::text='Leader' THEN p.leader_salary_min ELSE p.normal_salary_min END) AND (CASE WHEN r.role::text='Leader' THEN p.leader_salary_max ELSE p.normal_salary_max END) OR NOT EXISTS (SELECT 1 FROM public.rider_contracts rc WHERE rc.rider_id=r.id AND rc.club_id=cid AND rc.status='active' AND rc.salary_weekly=r.salary))) THEN RAISE EXCEPTION 'Salary or contract mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.clubs c JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (SELECT sum(r.market_value) FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id WHERE cr.club_id=cid) BETWEEN p.squad_market_value_min AND p.squad_market_value_max) THEN RAISE EXCEPTION 'Squad market value mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.club_finance_summary f WHERE f.club_id=cid AND f.wage_total=(SELECT sum(rc.salary_weekly) FROM public.rider_contracts rc WHERE rc.club_id=cid AND rc.status='active')) THEN RAISE EXCEPTION 'Wage total mismatch'; END IF;
RAISE NOTICE 'PASS: proteam audit, sponsor replacement and repeat conversion';
END $assert$;
SELECT count(*) AS riders,min(salary),max(salary),sum(market_value) AS squad_value FROM saturn_snapshot;
ROLLBACK;

BEGIN;
DO $$
BEGIN
 IF current_database() <> 'guest_tier_migration_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF (SELECT count(*) FROM public.clubs WHERE is_ai IS NOT TRUE) <> 0 THEN RAISE EXCEPTION 'Expected empty test database'; END IF;
 IF (SELECT count(*) FROM public.team_tier_balance_profiles WHERE tier_key IN ('amateur','continental','proteam','worldteam')) <> 4 THEN RAISE EXCEPTION 'Missing tier profiles'; END IF;
END $$;
UPDATE public.clubs SET club_tier='continental',world_tier=3,tier2_division=NULL,tier3_division='CONTINENTAL_EUROPE',amateur_division=NULL WHERE id='20000000-0000-4000-8000-000000000005';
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
UPDATE auth.users SET is_anonymous=false,email_confirmed_at=now(),encrypted_password='synthetic-test-only' WHERE id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
CREATE TEMP TABLE saturn_snapshot ON COMMIT DROP AS SELECT r.id,r.salary,r.market_value,r.overall FROM public.riders r JOIN public.club_riders cr ON cr.rider_id=r.id JOIN public.clubs c ON c.id=cr.club_id WHERE c.owner_user_id=auth.uid();
SELECT public.saturn_finalize_test_account_email_conversion_v1();
DO $assert$ DECLARE cid uuid; BEGIN
SELECT id INTO STRICT cid FROM public.clubs WHERE owner_user_id=auth.uid() AND club_tier='continental' AND cash_balance=1000000;
IF NOT EXISTS(SELECT 1 FROM private.saturn_converted_team_benefit_receipts_v1 WHERE club_id=cid AND status='applied' AND cash_before=500000 AND cash_after=1000000 AND overall_after BETWEEN 57 AND 61) THEN RAISE EXCEPTION 'Audit mismatch'; END IF;
IF (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='main')<>6 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='secondary')<>7 OR (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND sponsor_kind='technical')<>2 THEN RAISE EXCEPTION 'Sponsor count mismatch'; END IF;
IF EXISTS(SELECT 1 FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered' AND metadata->>'club_tier' IS DISTINCT FROM 'continental') THEN RAISE EXCEPTION 'Stale sponsor offer'; END IF;
IF EXISTS(SELECT 1 FROM saturn_snapshot s JOIN public.riders r ON r.id=s.id WHERE (s.salary,s.market_value,s.overall) IS DISTINCT FROM (r.salary,r.market_value,r.overall)) THEN RAISE EXCEPTION 'Repeated conversion changed riders'; END IF;
IF EXISTS (SELECT 1 FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id JOIN public.clubs c ON c.id=cr.club_id JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (r.salary NOT BETWEEN (CASE WHEN r.role::text='Leader' THEN p.leader_salary_min ELSE p.normal_salary_min END) AND (CASE WHEN r.role::text='Leader' THEN p.leader_salary_max ELSE p.normal_salary_max END) OR NOT EXISTS (SELECT 1 FROM public.rider_contracts rc WHERE rc.rider_id=r.id AND rc.club_id=cid AND rc.status='active' AND rc.salary_weekly=r.salary))) THEN RAISE EXCEPTION 'Salary or contract mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.clubs c JOIN public.team_tier_balance_profiles p ON p.tier_key=c.club_tier::text WHERE c.id=cid AND (SELECT sum(r.market_value) FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id WHERE cr.club_id=cid) BETWEEN p.squad_market_value_min AND p.squad_market_value_max) THEN RAISE EXCEPTION 'Squad market value mismatch'; END IF;
IF NOT EXISTS (SELECT 1 FROM public.club_finance_summary f WHERE f.club_id=cid AND f.wage_total=(SELECT sum(rc.salary_weekly) FROM public.rider_contracts rc WHERE rc.club_id=cid AND rc.status='active')) THEN RAISE EXCEPTION 'Wage total mismatch'; END IF;
RAISE NOTICE 'PASS: continental audit, sponsor replacement and repeat conversion';
END $assert$;
SELECT count(*) AS riders,min(salary),max(salary),sum(market_value) AS squad_value FROM saturn_snapshot;
ROLLBACK;

