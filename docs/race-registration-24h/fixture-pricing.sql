-- Actual legacy vs v2 pricing and deadline tests. Run after scheduler and engine fixtures.
\set ON_ERROR_STOP on
SET TIME ZONE 'Pacific/Honolulu';
SELECT set_config('request.jwt.claim.role','service_role',false),set_config('fixture.uid','',false),set_config('app.race_prep_participating_club_id','',false);
UPDATE private.fixture_clock SET now_game='2000-04-06 00:01+00';
INSERT INTO public.club_team_policies VALUES(md5('schedclub2')::uuid,'economy','standard','standard_vans','basic','shared');
INSERT INTO public.club_staff(id,club_id,is_active,role_type,staff_name,salary_weekly) VALUES(md5('price-staff')::uuid,md5('schedclub2')::uuid,true,'sport_director','Synthetic Director',1000);
INSERT INTO public.club_team_buses(id,club_id) VALUES(md5('price-bus')::uuid,md5('schedclub2')::uuid);
CREATE FUNCTION private.fixture_price(p_legacy boolean DEFAULT false) RETURNS jsonb LANGUAGE plpgsql AS $$
 DECLARE rid uuid:='00000000-0000-0000-0000-000000000008'; cid uuid:=md5('schedclub2')::uuid;
 riders uuid[]:=ARRAY[md5('schedrider2-1')::uuid,md5('schedrider2-2')::uuid];
 staff uuid[]:=ARRAY[md5('price-staff')::uuid];
 assets jsonb:=jsonb_build_array(jsonb_build_object('asset_key','team_bus','asset_id',md5('price-bus')::uuid));
 BEGIN
 IF p_legacy THEN RETURN private.fixture_legacy_quote(rid,cid,riders,staff,assets,'{}',NULL); END IF;
 RETURN public.quote_race_preparation_with_bonus_v1(rid,cid,riders,staff,assets,'{}',NULL);
 END $$;
CREATE TEMP TABLE price_comparisons(country text,legacy jsonb,v2 jsonb);
DO $$
 DECLARE country text;
 BEGIN
 FOREACH country IN ARRAY ARRAY['DE','FR','RS','AU','US','XX'] LOOP
 UPDATE public.races SET country_code=country WHERE id='00000000-0000-0000-0000-000000000008';
 INSERT INTO price_comparisons VALUES(country,private.fixture_price(true),private.fixture_price(false));
 END LOOP;
 END $$;
SELECT private.assert_fixture((SELECT count(*)=6 AND bool_and(legacy->'cost_breakdown'=v2->'cost_breakdown') FROM price_comparisons),'all six destination price breakdowns equal legacy');
SELECT country, v2->>'is_valid' AS is_valid, v2->'errors' AS errors, v2->'warnings' AS warnings FROM price_comparisons ORDER BY country;
SELECT private.assert_fixture((SELECT bool_and((v2->>'is_valid')::boolean) FROM price_comparisons),'actual quote validates before lock in all destinations');
SELECT private.assert_fixture((SELECT (v2#>>'{cost_breakdown,total_cost_cash}')::int=2735 FROM price_comparisons WHERE country='DE'),'domestic actual price equals independent expected component sum');
SELECT private.assert_fixture((SELECT (v2#>>'{cost_breakdown,total_cost_cash}')::int>(SELECT (v2#>>'{cost_breakdown,total_cost_cash}')::int FROM price_comparisons WHERE country='DE') FROM price_comparisons WHERE country='AU'),'long distance costs more than domestic');
UPDATE public.races SET country_code='DE' WHERE id='00000000-0000-0000-0000-000000000008';
UPDATE private.fixture_clock SET now_game='2000-04-19 14:29+00';
SELECT set_config('request.jwt.claim.role','authenticated',false),set_config('fixture.uid',md5('scheduser2')::uuid::text,false);
SELECT private.assert_fixture((private.fixture_price(false)->>'is_valid')::boolean,'actual quote valid for manager before exact lock');
UPDATE private.fixture_clock SET now_game='2000-04-19 14:30+00';
SELECT private.assert_fixture(NOT (private.fixture_price(false)->>'is_valid')::boolean,'actual manager quote blocked at exact lock');
UPDATE private.fixture_clock SET now_game='2000-04-20 00:01+00';
SELECT private.assert_fixture(NOT (private.fixture_price(false)->>'is_valid')::boolean,'actual manager quote remains blocked after midnight');
SELECT set_config('request.jwt.claim.role','service_role',false),set_config('fixture.uid','',false);
SELECT private.assert_fixture((private.fixture_price(false)->>'is_valid')::boolean,'actual scheduler quote valid after midnight');
SELECT private.assert_fixture(private.fixture_price(false)->'cost_breakdown'=(SELECT v2->'cost_breakdown' FROM price_comparisons WHERE country='DE'),'after-midnight quote retains exact price');
SELECT private.assert_fixture(NOT (private.fixture_price(true)->>'is_valid')::boolean,'legacy quote would reject the same after-midnight plan');
UPDATE private.fixture_clock SET now_game='2000-04-20 14:30+00';
SELECT private.assert_fixture(NOT (private.fixture_price(false)->>'is_valid')::boolean,'actual scheduler quote blocked at race start');
SELECT country,v2#>>'{cost_breakdown,total_cost_cash}' AS total_cash FROM price_comparisons ORDER BY country;
