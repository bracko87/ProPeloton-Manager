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
