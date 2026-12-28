\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'ppm_annual_funding_e2e_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs) THEN RAISE EXCEPTION 'Expected empty fixture database'; END IF;
END $$;
CREATE TEMP TABLE qa_countries(code text PRIMARY KEY,name text);
INSERT INTO qa_countries VALUES ('DE','Germany'),('RS','Serbia'),('FR','France'),('US','United States'),('BR','Brazil'),('SE','Sweden'),('ZA','South Africa'),('EG','Egypt'),('IN','India'),('JP','Japan'),('AU','Australia'),('KZ','Kazakhstan');
INSERT INTO public.countries(code,name,is_selectable) SELECT code,name,true FROM qa_countries ON CONFLICT DO NOTHING;
CREATE TEMP TABLE qa_seed AS SELECT i, (ARRAY['DE','RS','FR','US','BR','SE','ZA','EG','IN','JP','AU','KZ'])[1+((i-1)%12)] country_code FROM generate_series(1,144) i;
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
SELECT 'Annual QA Team '||i,country_code,'#123456','#654321','annual-funding-qa/fixture.svg',
(CASE WHEN i<=16 THEN 'worldteam' WHEN i<=36 THEN 'proteam' WHEN i<=100 THEN 'continental' ELSE 'amateur' END)::public.club_tier,
CASE WHEN i BETWEEN 17 AND 36 THEN 'PRO_EAST' END,
CASE WHEN i BETWEEN 37 AND 100 THEN 'CONTINENTAL_EUROPE' END,CASE WHEN i>100 THEN 'CENTRAL_EUROPE' END,true,true,'main'
FROM qa_seed;
ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.youth_academies(club_id,is_ai,is_active,activated_season,renewed_through_season)
SELECT id,true,true,1,1 FROM public.clubs WHERE name LIKE 'Annual QA Team %'
ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.clubs WHERE name LIKE 'Annual QA Team %')<>144 OR (SELECT count(*) FROM public.youth_academies)<>144 THEN RAISE EXCEPTION 'Fixture count mismatch'; END IF;
 RAISE NOTICE 'PASS: 144 synthetic clubs and academies created';
END $$;
SELECT club_tier,count(*) FROM public.clubs GROUP BY 1;
SELECT public.ensure_youth_competition_memberships_v1(1);
SELECT competition_class,division_code,count(*) FROM public.youth_academy_competition_memberships GROUP BY 1,2;
SELECT jsonb_pretty(public.season_transition_extended_modules_preflight_v1(1,2));
DO $$ BEGIN
 IF (SELECT count(DISTINCT club_tier) FROM public.clubs)<>4 THEN RAISE EXCEPTION 'Missing senior tier'; END IF;
 IF NOT coalesce((public.season_transition_extended_modules_preflight_v1(1,2)->>'ok')::boolean,false) THEN RAISE EXCEPTION 'Extended preflight failed'; END IF;
END $$;
SELECT public.snapshot_team_rankings_for_season_v1(1);
SELECT public.sync_team_ranking_past_winners_from_snapshot_v1(1);
SELECT division,count(*),min(final_position),max(final_position) FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.team_ranking_season_snapshots WHERE season_number=1)<>144 THEN RAISE EXCEPTION 'Incomplete snapshot'; END IF;
 IF EXISTS(SELECT 1 FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division HAVING count(*)<>count(DISTINCT final_position) OR min(final_position)<>1 OR max(final_position)<>count(*)) THEN RAISE EXCEPTION 'Invalid ranking positions'; END IF;
 IF (SELECT count(*) FROM public.team_ranking_past_winners WHERE season_number=1)<>(SELECT count(DISTINCT division) FROM public.team_ranking_season_snapshots WHERE season_number=1) THEN RAISE EXCEPTION 'Incomplete winners'; END IF;
 IF public.snapshot_team_rankings_for_season_v1(1)<>144 THEN RAISE EXCEPTION 'Snapshot retry failed'; END IF;
 RAISE NOTICE 'PASS: canonical ranking snapshot, division winners and repeated snapshot';
END $$;
INSERT INTO public.team_tier_balance_profiles SELECT * FROM jsonb_populate_recordset(NULL::public.team_tier_balance_profiles,'[{"metadata":{"label":"Developing/U23 starting balance","funding":"parent_club"},"tier_key":"developing_u23","club_type":"developing","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-27T12:15:59.253219+00:00","potential_max":90,"potential_min":55,"avg_overall_max":53,"avg_overall_min":49,"rare_cap_overall":60,"leader_salary_max":800,"leader_salary_min":300,"normal_salary_max":700,"normal_salary_min":150,"rider_max_overall":58,"rider_min_overall":46,"ai_finance_enabled":false,"avg_overall_target":51,"starting_cash_user":0,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":800000,"squad_market_value_min":300000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"Amateur starting balance"},"tier_key":"amateur","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":70,"potential_min":35,"avg_overall_max":55,"avg_overall_min":50,"rare_cap_overall":63,"leader_salary_max":1728,"leader_salary_min":800,"normal_salary_max":600,"normal_salary_min":200,"rider_max_overall":61,"rider_min_overall":46,"ai_finance_enabled":false,"avg_overall_target":52,"starting_cash_user":500000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":1000000,"squad_market_value_min":500000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"Continental starting balance"},"tier_key":"continental","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":75,"potential_min":40,"avg_overall_max":61,"avg_overall_min":57,"rare_cap_overall":69,"leader_salary_max":2000,"leader_salary_min":1300,"normal_salary_max":1300,"normal_salary_min":500,"rider_max_overall":67,"rider_min_overall":52,"ai_finance_enabled":false,"avg_overall_target":59,"starting_cash_user":1000000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":3000000,"squad_market_value_min":1000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"ProTeam starting balance"},"tier_key":"proteam","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":80,"potential_min":45,"avg_overall_max":68,"avg_overall_min":64,"rare_cap_overall":77,"leader_salary_max":4000,"leader_salary_min":2500,"normal_salary_max":3000,"normal_salary_min":1728,"rider_max_overall":75,"rider_min_overall":59,"ai_finance_enabled":false,"avg_overall_target":66,"starting_cash_user":1600000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":10000000,"squad_market_value_min":3000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"WorldTeam starting balance"},"tier_key":"worldteam","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":85,"potential_min":50,"avg_overall_max":75,"avg_overall_min":72,"rare_cap_overall":84,"leader_salary_max":15000,"leader_salary_min":6000,"normal_salary_max":6000,"normal_salary_min":2500,"rider_max_overall":82,"rider_min_overall":66,"ai_finance_enabled":false,"avg_overall_target":73,"starting_cash_user":2500000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":30000000,"squad_market_value_min":10000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"}]'::jsonb) ON CONFLICT DO NOTHING;
INSERT INTO public.first_names_master(country_code,first_name)
SELECT code, n FROM qa_countries CROSS JOIN unnest(ARRAY['Alex','Daniel','Martin','Lucas','Thomas','David']) n ON CONFLICT DO NOTHING;
INSERT INTO public.last_names_master(country_code,last_name)
SELECT code, 'Fixture'||code||i FROM qa_countries CROSS JOIN generate_series(1,30) i ON CONFLICT DO NOTHING;
DO $$ DECLARE fixture_club record; i integer; BEGIN
 FOR fixture_club IN SELECT id FROM public.clubs WHERE name LIKE 'Annual QA Team %' ORDER BY name LOOP
 FOR i IN 1..12 LOOP
 PERFORM public.generate_ai_roster_depth_rider_v1(fixture_club.id,(CASE i WHEN 1 THEN 'Leader' WHEN 2 THEN 'Sprinter' WHEN 3 THEN 'Climber' WHEN 4 THEN 'Breakaway' ELSE 'Domestique' END)::public.rider_role);
 END LOOP;
 END LOOP;
 IF (SELECT count(*) FROM public.club_riders)<>1728 THEN RAISE EXCEPTION 'Roster count mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs c LEFT JOIN public.club_riders cr ON cr.club_id=c.id GROUP BY c.id HAVING count(cr.rider_id)<>12) THEN RAISE EXCEPTION 'Incomplete club roster'; END IF;
 IF EXISTS(SELECT 1 FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id WHERE r.contract_expires_at IS NULL OR r.contract_expires_at<=public.get_current_game_date_date()) THEN RAISE EXCEPTION 'Invalid rider contract'; END IF;
 RAISE NOTICE 'PASS: 1728 generated riders, 12 per club, valid contract expiration';
END $$;
SELECT c.club_tier,count(*) FROM public.club_riders cr JOIN public.clubs c ON c.id=cr.club_id GROUP BY 1;
DO $$ DECLARE fixture_club record; BEGIN
 FOR fixture_club IN SELECT id FROM public.clubs WHERE name LIKE 'Annual QA Team %' LOOP
  PERFORM public.initialize_club_rider_contracts(fixture_club.id);
  PERFORM public.initialize_club_rider_contracts(fixture_club.id);
 END LOOP;
 IF (SELECT count(*) FROM public.rider_contracts WHERE status='active')<>1728 THEN RAISE EXCEPTION 'Active contract count mismatch'; END IF;
 IF (SELECT count(*) FROM public.rider_payroll_state)<>1728 THEN RAISE EXCEPTION 'Payroll count mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM public.club_riders cr LEFT JOIN public.rider_contracts rc ON rc.rider_id=cr.rider_id AND rc.club_id=cr.club_id AND rc.status='active' WHERE rc.id IS NULL) THEN RAISE EXCEPTION 'Missing matching contract'; END IF;
 RAISE NOTICE 'PASS: 1728 active contracts and payroll records; repeated initialization safe';
END $$;
INSERT INTO public.season_transition_control_v1(id,timeline_id,is_armed) VALUES(true,gen_random_uuid(),false) ON CONFLICT(id) DO NOTHING;
SELECT public.admin_start_new_season_transition_timeline_v1(1,'Isolated annual funding QA');
SELECT * FROM public.season_transition_control_v1;
SELECT jsonb_pretty(public.season_transition_engine_preflight_v2(1,2,'lab'));
-- Advance only the isolated fixture clock to the source season end.
UPDATE public.game_state SET is_paused=true,month_number=12,day_number=31,hour_number=23,minute_number=59 WHERE id=true;
DO $$ BEGIN
 IF public.get_current_season_number()<>1 OR public.get_current_game_date_date() IS DISTINCT FROM public.get_game_date_for_season_end(1)::date THEN
 RAISE EXCEPTION 'Source season-end clock mismatch';
 END IF;
END $$;
SELECT public.season_transition_lab_register_checkpoint_v1('Annual funding isolated QA',1,'database_clone',NULL,'Rollback-only synthetic fixture');
SELECT id,status FROM public.season_transition_lab_checkpoints_v1;
DO $$ DECLARE cid uuid; report jsonb; BEGIN
 SELECT id INTO STRICT cid FROM public.season_transition_lab_checkpoints_v1 WHERE status='registered';
 report:=public.season_transition_lab_verify_checkpoint_v2(cid);
 RAISE NOTICE 'Checkpoint verification: %',report;
 IF NOT coalesce((report->>'ok')::boolean,false) THEN RAISE EXCEPTION 'Checkpoint verification failed'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.season_transition_lab_checkpoints_v1 WHERE id=cid AND status='ready') THEN RAISE EXCEPTION 'Checkpoint not ready'; END IF;
 RAISE NOTICE 'PASS: actual checkpoint verification and ready status';
END $$;
SELECT jsonb_pretty(public.season_transition_engine_preflight_v2(1,2,'lab'));
ROLLBACK;
