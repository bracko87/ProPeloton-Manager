\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'ppm_annual_funding_e2e_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs) THEN RAISE EXCEPTION 'Expected empty fixture database'; END IF;
END $$;
INSERT INTO public.countries(code,name,is_selectable) VALUES ('QX','Annual Funding QA Fixture',false) ON CONFLICT DO NOTHING;
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
SELECT 'Annual QA Team '||i,'QX','#123456','#654321','annual-funding-qa/fixture.svg',
(CASE WHEN i<=16 THEN 'worldteam' WHEN i<=36 THEN 'proteam' ELSE 'continental' END)::public.club_tier,
CASE WHEN i BETWEEN 17 AND 36 THEN 'PRO_EAST' END,
CASE WHEN i>36 THEN 'CONTINENTAL_EUROPE' END,NULL,true,true,'main'
FROM generate_series(1,56) i;
ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.youth_academies(club_id,is_ai,is_active,activated_season,renewed_through_season)
SELECT id,true,true,1,1 FROM public.clubs WHERE name LIKE 'Annual QA Team %'
ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.clubs WHERE name LIKE 'Annual QA Team %')<>56 OR (SELECT count(*) FROM public.youth_academies)<>56 THEN RAISE EXCEPTION 'Fixture count mismatch'; END IF;
 RAISE NOTICE 'PASS: 56 synthetic clubs and academies created';
END $$;
SELECT club_tier,count(*) FROM public.clubs GROUP BY 1;
SELECT public.ensure_youth_competition_memberships_v1(1);
SELECT competition_class,division_code,count(*) FROM public.youth_academy_competition_memberships GROUP BY 1,2;
SELECT jsonb_pretty(public.season_transition_extended_modules_preflight_v1(1,2));
ROLLBACK;
