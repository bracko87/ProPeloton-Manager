-- Run after policy.sql in isolated PostgreSQL.
DO $$
DECLARE r record; t text; i integer; prev bigint; expected bigint;
BEGIN
FOR t IN SELECT unnest(ARRAY['worldteam','proteam','continental','amateur']) LOOP
 prev:=NULL;
 FOR i IN 1..25 LOOP
 SELECT * INTO r FROM public.calculate_team_annual_funding_v1(2,t,t,i);
 IF r.promotion_reward<>0 OR r.base_funding<>CASE t WHEN 'worldteam' THEN 1500000 WHEN 'proteam' THEN 1000000 WHEN 'continental' THEN 700000 ELSE 400000 END THEN RAISE EXCEPTION 'Base mismatch % %',t,i; END IF;
 IF prev IS NOT NULL AND (r.position_bonus>prev OR (i<=20 AND r.position_bonus=prev)) THEN RAISE EXCEPTION 'Bonus order mismatch % %',t,i; END IF;
 IF i=1 AND r.position_bonus<>CASE t WHEN 'worldteam' THEN 500000 WHEN 'proteam' THEN 300000 WHEN 'continental' THEN 200000 ELSE 100000 END THEN RAISE EXCEPTION 'Maximum mismatch'; END IF;
 IF i>=20 AND r.position_bonus<>CASE WHEN t IN ('worldteam','proteam') THEN 20000 ELSE 10000 END THEN RAISE EXCEPTION 'Minimum mismatch'; END IF;
 prev:=r.position_bonus;
 END LOOP;
END LOOP;
FOR r IN SELECT * FROM (VALUES ('proteam','worldteam',1800000),('continental','proteam',1150000),('amateur','continental',800000),('worldteam','proteam',1000000),('proteam','continental',700000),('continental','amateur',400000)) x(s,t,total) LOOP
 SELECT base_funding+position_bonus+promotion_reward INTO expected FROM public.calculate_team_annual_funding_v1(2,r.s,r.t,1) WHERE position_bonus=0;
 IF expected IS DISTINCT FROM r.total THEN RAISE EXCEPTION 'Movement mismatch %',r; END IF;
END LOOP;
SELECT * INTO r FROM public.calculate_team_annual_funding_v1(1,'worldteam','worldteam',1);
IF r.base_funding+r.position_bonus+r.promotion_reward<>0 THEN RAISE EXCEPTION 'Season 1 changed'; END IF;
RAISE NOTICE 'PASS: 100 ranking cases, six movement cases, Season 1';
END $$;
