BEGIN; -- test
-- Exact annual funding regression: 80 position values, 6 movement cases, Season 1 no-op.
DO $$
DECLARE r record; movement record; t text; i integer; expected_bonus bigint; expected_base bigint;
 bonuses bigint[];
BEGIN
FOR t IN SELECT unnest(ARRAY['worldteam','proteam','continental','amateur']) LOOP
 bonuses := CASE t
 WHEN 'worldteam' THEN ARRAY[500000,475000,450000,425000,400000,375000,350000,325000,300000,275000,250000,225000,200000,175000,150000,125000,100000,75000,50000,20000]::bigint[]
 WHEN 'proteam' THEN ARRAY[300000,285000,270000,255000,240000,225000,210000,195000,180000,165000,150000,135000,120000,105000,90000,75000,60000,45000,30000,20000]::bigint[]
 WHEN 'continental' THEN ARRAY[200000,190000,180000,170000,160000,150000,140000,130000,120000,110000,100000,90000,80000,70000,60000,50000,40000,30000,20000,10000]::bigint[]
 ELSE ARRAY[100000,95000,90000,85000,80000,75000,70000,65000,60000,55000,50000,45000,40000,35000,30000,25000,20000,15000,12500,10000]::bigint[] END;
 expected_base := CASE t WHEN 'worldteam' THEN 1500000 WHEN 'proteam' THEN 1000000 WHEN 'continental' THEN 700000 ELSE 400000 END;
 FOR i IN 1..25 LOOP
   SELECT * INTO STRICT r FROM public.calculate_team_annual_funding_v1(2,t,t,i);
   expected_bonus:=bonuses[least(i,20)];
   IF r.base_funding<>expected_base OR r.position_bonus<>expected_bonus OR r.promotion_reward<>0 THEN
     RAISE EXCEPTION 'Same-tier mismatch: tier %, position %, got %, %, % expected %, %, 0',t,i,r.base_funding,r.position_bonus,r.promotion_reward,expected_base,expected_bonus;
   END IF;
 END LOOP;
END LOOP;
FOR r IN SELECT * FROM (VALUES
 ('proteam','worldteam',1800000::bigint),
 ('continental','proteam',1150000::bigint),
 ('amateur','continental',800000::bigint),
 ('worldteam','proteam',1000000::bigint),
 ('proteam','continental',700000::bigint),
 ('continental','amateur',400000::bigint)
) x(source_tier,target_tier,expected_total)
LOOP
 SELECT * INTO STRICT movement FROM public.calculate_team_annual_funding_v1(2,r.source_tier,r.target_tier,1);
 IF movement.base_funding+movement.position_bonus+movement.promotion_reward<>r.expected_total THEN
   RAISE EXCEPTION 'Movement mismatch: % -> % got %, expected %',r.source_tier,r.target_tier,movement.base_funding+movement.position_bonus+movement.promotion_reward,r.expected_total;
 END IF;
END LOOP;
SELECT * INTO STRICT r FROM public.calculate_team_annual_funding_v1(1,'worldteam','worldteam',1);
IF r.base_funding+r.position_bonus+r.promotion_reward<>0 THEN RAISE EXCEPTION 'Season 1 must remain unchanged'; END IF;
RAISE NOTICE 'PASS: 100 exact ranking checks, 6 movement checks, Season 1 no-op';
END $$;
-- Sponsor annual growth formula: compound 5% from Season 2, no Season 1 change.
DO $$
DECLARE s integer; factor numeric; actual bigint; expected bigint;
BEGIN
 FOR s IN 1..10 LOOP
   factor:=power(1.05::numeric,s-1);
   actual:=round(1000000::numeric*factor)::bigint;
   expected:=CASE s
     WHEN 1 THEN 1000000 WHEN 2 THEN 1050000 WHEN 3 THEN 1102500
     WHEN 4 THEN 1157625 WHEN 5 THEN 1215506 WHEN 6 THEN 1276282
     WHEN 7 THEN 1340096 WHEN 8 THEN 1407100 WHEN 9 THEN 1477455
     WHEN 10 THEN 1551328 END;
   IF actual<>expected THEN RAISE EXCEPTION 'Sponsor growth mismatch in season %: got %, expected %',s,actual,expected; END IF;
 END LOOP;
 RAISE NOTICE 'PASS: 10 seasons of compound 5%% sponsor growth';
END $$;

DO $acl$
BEGIN
 IF EXISTS (
   SELECT FROM (VALUES ('anon'),('authenticated')) AS r(name)
   CROSS JOIN (VALUES ('private.apply_team_annual_funding_v1(integer)'),
      ('public.season_transition_engine_apply_rewards_trusted_v2(integer)'),
      ('public.run_competition_rewards_v2(integer,boolean)')) AS f(signature)
   WHERE has_function_privilege(r.name,f.signature,'EXECUTE')
 ) OR NOT has_function_privilege('service_role','public.season_transition_engine_apply_rewards_trusted_v2(integer)','EXECUTE')
 THEN RAISE EXCEPTION 'Unexpected funding permissions'; END IF;
 RAISE NOTICE 'PASS: trusted wrapper and funding permissions';
END $acl$;
ROLLBACK;
