\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'ppm_annual_funding_e2e_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs) THEN RAISE EXCEPTION 'Expected empty fixture database'; END IF;
END $$;
CREATE TEMP TABLE qa_countries(code text PRIMARY KEY,name text);
INSERT INTO qa_countries VALUES ('DE','Germany'),('RS','Serbia'),('FR','France'),('US','United States'),('BR','Brazil'),('SE','Sweden'),('ZA','South Africa'),('EG','Egypt'),('IN','India'),('JP','Japan'),('AU','Australia'),('KZ','Kazakhstan');
INSERT INTO public.countries(code,name,is_selectable) SELECT code,name,true FROM qa_countries ON CONFLICT DO NOTHING;
CREATE TEMP TABLE qa_seed AS SELECT i, (ARRAY['DE','RS','FR','US','BR','SE','ZA','EG','IN','JP','AU','KZ'])[1+((i-1)%12)] country_code FROM generate_series(1,100) i;
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
SELECT 'Annual QA Team '||i,country_code,'#123456','#654321','annual-funding-qa/fixture.svg',
(CASE WHEN i<=16 THEN 'worldteam' WHEN i<=36 THEN 'proteam' ELSE 'continental' END)::public.club_tier,
CASE WHEN i BETWEEN 17 AND 36 THEN 'PRO_EAST' END,
CASE WHEN i>36 THEN 'CONTINENTAL_EUROPE' END,NULL,true,true,'main'
FROM qa_seed;
ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.youth_academies(club_id,is_ai,is_active,activated_season,renewed_through_season)
SELECT id,true,true,1,1 FROM public.clubs WHERE name LIKE 'Annual QA Team %'
ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.clubs WHERE name LIKE 'Annual QA Team %')<>100 OR (SELECT count(*) FROM public.youth_academies)<>100 THEN RAISE EXCEPTION 'Fixture count mismatch'; END IF;
 RAISE NOTICE 'PASS: 100 synthetic clubs and academies created';
END $$;
SELECT club_tier,count(*) FROM public.clubs GROUP BY 1;
SELECT public.ensure_youth_competition_memberships_v1(1);
SELECT competition_class,division_code,count(*) FROM public.youth_academy_competition_memberships GROUP BY 1,2;
SELECT jsonb_pretty(public.season_transition_extended_modules_preflight_v1(1,2));
SELECT public.snapshot_team_rankings_for_season_v1(1);
SELECT public.sync_team_ranking_past_winners_from_snapshot_v1(1);
SELECT division,count(*),min(final_position),max(final_position) FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.team_ranking_season_snapshots WHERE season_number=1)<>100 THEN RAISE EXCEPTION 'Incomplete snapshot'; END IF;
 IF EXISTS(SELECT 1 FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division HAVING count(*)<>count(DISTINCT final_position) OR min(final_position)<>1 OR max(final_position)<>count(*)) THEN RAISE EXCEPTION 'Invalid ranking positions'; END IF;
 IF (SELECT count(*) FROM public.team_ranking_past_winners WHERE season_number=1)<>(SELECT count(DISTINCT division) FROM public.team_ranking_season_snapshots WHERE season_number=1) THEN RAISE EXCEPTION 'Incomplete winners'; END IF;
 IF public.snapshot_team_rankings_for_season_v1(1)<>100 THEN RAISE EXCEPTION 'Snapshot retry failed'; END IF;
 RAISE NOTICE 'PASS: canonical ranking snapshot, division winners and repeated snapshot';
END $$;
ROLLBACK;
