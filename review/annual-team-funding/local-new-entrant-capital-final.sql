\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'ppm_annual_funding_e2e_test'
    OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
    OR inet_server_port() IS DISTINCT FROM 55432 THEN
   RAISE EXCEPTION 'Wrong database: expected local ppm_annual_funding_e2e_test on 127.0.0.1:55432';
 END IF;
 IF public.get_current_season_number() <> 1 THEN
   RAISE EXCEPTION 'Fixture test expects isolated database at Season 1';
 END IF;
END $$;

-- Issue #360: isolated policy helper; not a deployment migration.
CREATE OR REPLACE FUNCTION public.calculate_team_annual_funding_v1(
 p_target_season integer, p_source_tier text, p_target_tier text, p_final_position integer
) RETURNS TABLE(base_funding bigint, position_bonus bigint, promotion_reward bigint)
LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 tiers text[] := ARRAY['worldteam','proteam','continental','amateur'];
 bases bigint[] := ARRAY[1500000,1000000,700000,400000];
 promotions bigint[] := ARRAY[300000,150000,100000,0];
 s integer := array_position(tiers,p_source_tier);
 t integer := array_position(tiers,p_target_tier);
 bonuses bigint[];
BEGIN
 IF p_target_season IS NULL OR p_target_season < 1 THEN RAISE EXCEPTION 'Invalid target season'; END IF;
 IF p_target_season = 1 THEN RETURN QUERY SELECT 0::bigint,0::bigint,0::bigint; RETURN; END IF;
 IF s IS NULL OR t IS NULL THEN RAISE EXCEPTION 'Unknown tier'; END IF;
 IF abs(s-t)>1 THEN RAISE EXCEPTION 'Non-adjacent movement requires review'; END IF;
 IF s=t AND (p_final_position IS NULL OR p_final_position<1) THEN RAISE EXCEPTION 'Missing final position'; END IF;
 bonuses := CASE t WHEN 1 THEN ARRAY[500000,475000,450000,425000,400000,375000,350000,325000,300000,275000,250000,225000,200000,175000,150000,125000,100000,75000,50000,20000]::bigint[] WHEN 2 THEN ARRAY[300000,285000,270000,255000,240000,225000,210000,195000,180000,165000,150000,135000,120000,105000,90000,75000,60000,45000,30000,20000]::bigint[] WHEN 3 THEN ARRAY[200000,190000,180000,170000,160000,150000,140000,130000,120000,110000,100000,90000,80000,70000,60000,50000,40000,30000,20000,10000]::bigint[] WHEN 4 THEN ARRAY[100000,95000,90000,85000,80000,75000,70000,65000,60000,55000,50000,45000,40000,35000,30000,25000,20000,15000,12500,10000]::bigint[] END;
 RETURN QUERY SELECT bases[t], CASE WHEN s=t THEN bonuses[least(p_final_position,20)] ELSE 0::bigint END, CASE WHEN t<s THEN promotions[t] ELSE 0::bigint END;
END;
$$;
REVOKE ALL ON FUNCTION public.calculate_team_annual_funding_v1(integer,text,text,integer) FROM PUBLIC, anon, authenticated;

-- Review only. Uses the verified finance ledger schema. Not a production migration.
CREATE OR REPLACE FUNCTION private.apply_team_annual_funding_v1(p_source_season integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 target integer := p_source_season+1;
 r record; a record; item record;
 treasury uuid; account uuid; tx uuid; ref uuid;
 paid bigint:=0; count_paid integer:=0;
 timeline uuid;
BEGIN
 IF p_source_season IS NULL OR p_source_season<1 OR public.get_current_season_number() IS DISTINCT FROM target THEN
   RAISE EXCEPTION 'Invalid annual funding season';
 END IF;
 PERFORM pg_advisory_xact_lock(360,target);
 SELECT timeline_id INTO STRICT timeline FROM public.season_transition_control_v1 WHERE id=true;
 IF NOT EXISTS (
   SELECT 1 FROM public.season_transition_runs_v1 tr
   WHERE tr.timeline_id=timeline AND tr.source_season=p_source_season
     AND tr.target_season=target AND tr.status='completed'
 ) THEN RAISE EXCEPTION 'Completed current-timeline transition required'; END IF;
 SELECT id INTO STRICT treasury FROM finance.accounts
 WHERE system_code='TREASURY' AND currency='CASH' AND kind='main';
 FOR r IN
   SELECT s.club_id,s.club_tier source_tier,c.club_tier::text target_tier,s.final_position
   FROM public.team_ranking_season_snapshots s
   JOIN public.clubs c ON c.id=s.club_id
   WHERE s.season_number=p_source_season AND c.deleted_at IS NULL
     AND c.is_active AND c.club_type='main'
   ORDER BY s.club_id
 LOOP
   SELECT * INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.source_tier,r.target_tier,r.final_position);
   INSERT INTO finance.accounts(club_id,currency,kind)
   VALUES(r.club_id,'CASH','main') ON CONFLICT(club_id,currency,kind) DO NOTHING;
   SELECT id INTO STRICT account FROM finance.accounts
   WHERE club_id=r.club_id AND currency='CASH' AND kind='main';
   FOR item IN
     SELECT * FROM (VALUES
       ('team_annual_funding',a.base_funding,'Team Annual Funding'),
       ('annual_position_bonus',a.position_bonus,'Annual Position Bonus'),
       ('annual_promotion_reward',a.promotion_reward,'Promotion Reward')
     ) x(kind,amount,label) WHERE amount>0
   LOOP
     ref:=md5('annual-funding:'||target::text)::uuid;
     IF EXISTS(SELECT 1 FROM finance.event_locks l
       WHERE l.event_type=item.kind AND l.club_id=r.club_id AND l.ref_id=ref) THEN CONTINUE; END IF;
     INSERT INTO finance.transactions(type,metadata,idempotency_key)
     VALUES(item.kind,jsonb_build_object(
       'club_id',r.club_id,'source_season',p_source_season,'target_season',target,
       'source_tier',r.source_tier,'target_tier',r.target_tier,
       'final_position',r.final_position,'amount',item.amount,'label',item.label,
       'funding_policy_version','annual_funding_v1'
     ),item.kind||':'||target||':'||r.club_id)
     RETURNING id INTO tx;
     INSERT INTO finance.event_locks(event_type,club_id,ref_id,transaction_id)
     VALUES(item.kind,r.club_id,ref,tx);
     INSERT INTO finance.entries(transaction_id,account_id,amount,memo)
     VALUES(tx,treasury,-item.amount,item.label),(tx,account,item.amount,item.label);
     paid:=paid+item.amount; count_paid:=count_paid+1;
   END LOOP;
 END LOOP;
 RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',count_paid,'new_cash',paid);
END;
$$;
REVOKE ALL ON FUNCTION private.apply_team_annual_funding_v1(integer) FROM PUBLIC,anon,authenticated;


-- The isolated integration DB has no country seed data; add one fixture country.
-- The enclosing transaction rolls this row back with the test clubs.
INSERT INTO public.countries(code,name,is_selectable)
VALUES('QX','Annual Funding QA Fixture',false);

-- This is a finance-only fixture: skip automatic starter equipment seeding,
-- which depends on a populated equipment catalog not present in this test DB.
-- Keep all other club triggers (including finance account creation) enabled.
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;

CREATE TEMP TABLE annual_funding_fixture (
 club_id uuid PRIMARY KEY,
 source_tier text NOT NULL,
 target_tier text NOT NULL,
 final_position integer NOT NULL,
 division text NOT NULL,
 expected_credit bigint NOT NULL,
 initial_cash numeric NOT NULL
) ON COMMIT DROP;

WITH seed(name,source_tier,target_tier,final_position,expected_credit,division) AS (
 VALUES
 ('Annual Funding QA World Same','worldteam','worldteam',1,2000000::bigint,'annual-funding-qa-world-same'),
 ('Annual Funding QA Promoted','proteam','worldteam',1,1800000::bigint,'annual-funding-qa-promoted'),
 ('Annual Funding QA Relegated','worldteam','proteam',1,1000000::bigint,'annual-funding-qa-relegated'),
 ('Annual Funding QA Continental','continental','continental',1,900000::bigint,'annual-funding-qa-continental'),
 ('Annual Funding QA Amateur','amateur','amateur',1,500000::bigint,'annual-funding-qa-amateur')
), inserted AS (
 INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
 SELECT name,'QX','#123456','#654321','annual-funding-qa/fixture.svg',target_tier::public.club_tier,
   CASE WHEN target_tier='proteam' THEN 'PRO_EAST' END,
   CASE WHEN target_tier='continental' THEN 'CONTINENTAL_EUROPE' END,
   CASE WHEN target_tier='amateur' THEN 'CENTRAL_EUROPE' END,
   true,true,'main'
 FROM seed
 RETURNING id,name
)
INSERT INTO annual_funding_fixture(club_id,source_tier,target_tier,final_position,division,expected_credit,initial_cash)
SELECT i.id,s.source_tier,s.target_tier,s.final_position,s.division,s.expected_credit,0::numeric
FROM inserted i JOIN seed s ON s.name=i.name;

ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;

-- Synthetic owners only; bypass auth onboarding triggers, not financial triggers.
CREATE TEMP TABLE qa_owners ON COMMIT DROP AS SELECT club_id,gen_random_uuid() owner_id,row_number() over(order by club_id) n FROM annual_funding_fixture;
SET LOCAL session_replication_role=replica;
INSERT INTO auth.users(id,email,is_anonymous) SELECT owner_id,'annualqa'||n||'@example.invalid',false FROM qa_owners;
INSERT INTO public.profiles(id,username,email,has_created_club) SELECT owner_id,'annualqa'||n,'annualqa'||n||'@example.invalid',true FROM qa_owners;
UPDATE public.clubs c SET owner_user_id=o.owner_id,is_ai=false FROM qa_owners o WHERE c.id=o.club_id;
SET LOCAL session_replication_role=origin;
INSERT INTO finance.accounts(system_code,currency,kind) VALUES('TREASURY','CASH','main') ON CONFLICT DO NOTHING;
SET LOCAL request.jwt.claim.role='service_role';
SET LOCAL request.jwt.claims='{"role":"service_role"}';
DO $$ DECLARE f record; BEGIN
 FOR f IN SELECT club_id FROM annual_funding_fixture LOOP
 PERFORM public.finance_credit_to_club(f.club_id,123456,'new_club_bonus','TREASURY','qa-opening:'||f.club_id::text,'{}'::jsonb);
 END LOOP;
END $$;
SET CONSTRAINTS ALL IMMEDIATE;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM annual_funding_fixture f JOIN public.clubs c ON c.id=f.club_id WHERE c.cash_balance<>123456) THEN RAISE EXCEPTION 'Opening balance mismatch'; END IF;
END $$;
UPDATE annual_funding_fixture f SET initial_cash=c.cash_balance
FROM public.clubs c WHERE c.id=f.club_id;

INSERT INTO public.team_ranking_season_snapshots(
 season_number,division,club_id,club_name,country_code,club_tier,points,final_position,is_ai,is_active
)
SELECT 1,f.division,f.club_id,c.name,'QX',f.source_tier,1000,f.final_position,false,true
FROM annual_funding_fixture f JOIN public.clubs c ON c.id=f.club_id;

-- Isolate this fake completed transition from any existing test history.
UPDATE public.game_state SET season_number=2 WHERE id=true;
INSERT INTO public.season_transition_control_v1(
 id,timeline_id,is_armed,armed_source_season,armed_target_season,armed_at,armed_note
)
VALUES(true,gen_random_uuid(),false,NULL,NULL,NULL,'rollback-only annual funding fixture')
ON CONFLICT(id) DO UPDATE SET
 timeline_id=excluded.timeline_id,is_armed=false,armed_source_season=NULL,
 armed_target_season=NULL,armed_at=NULL,armed_note=excluded.armed_note;

INSERT INTO public.season_transition_runs_v1(timeline_id,source_season,target_season,status,finished_at)
SELECT timeline_id,1,2,'completed',now()
FROM public.season_transition_control_v1 WHERE id=true;

-- The isolated fixture may not contain the treasury account, so seed it transactionally.
INSERT INTO finance.accounts(system_code,currency,kind)
VALUES('TREASURY','CASH','main') ON CONFLICT DO NOTHING;


-- Restore missing local reference configuration from read-only production policy.
INSERT INTO public.team_tier_balance_profiles(tier_key,club_type,target_roster_size,domestic_rider_count,avg_overall_min,avg_overall_target,avg_overall_max,rider_min_overall,rider_max_overall,rare_cap_overall,potential_min,potential_max,normal_salary_min,normal_salary_max,leader_salary_min,leader_salary_max,squad_market_value_min,squad_market_value_max,starting_cash_user) VALUES
('amateur','main',10,10,50,52,55,46,61,63,35,70,200,600,800,1200,500000,1000000,500000),
('continental','main',10,10,57,59,61,52,67,69,40,75,500,1300,1300,2000,1000000,3000000,1000000),
('proteam','main',10,10,64,66,68,59,75,77,45,80,1200,3000,2500,4000,3000000,10000000,1600000),
('worldteam','main',10,10,72,73,75,66,82,84,50,85,2500,6000,6000,15000,10000000,30000000,2500000)
ON CONFLICT(tier_key) DO NOTHING;
-- New season entrants have no source-season ranking snapshot.
CREATE TEMP TABLE qa_new_entrants(club_id uuid, owner_id uuid, tier text, expected bigint) ON COMMIT DROP;
INSERT INTO qa_new_entrants SELECT gen_random_uuid(),gen_random_uuid(),tier,expected
FROM (VALUES ('worldteam',2500000),('proteam',1600000),('continental',1000000),('amateur',500000)) v(tier,expected);
SET LOCAL session_replication_role=replica;
INSERT INTO auth.users(id,email,is_anonymous) SELECT owner_id,owner_id::text||'@example.invalid',false FROM qa_new_entrants;
INSERT INTO public.profiles(id,username,email,has_created_club) SELECT owner_id,'newqa'||left(owner_id::text,8),owner_id::text||'@example.invalid',true FROM qa_new_entrants;
INSERT INTO public.clubs(id,owner_user_id,name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
SELECT club_id,owner_id,'Annual New QA '||tier,'QX','#123456','#654321','annual-funding-qa/fixture.svg',tier::public.club_tier,
CASE WHEN tier='proteam' THEN 'PRO_EAST' END,CASE WHEN tier='continental' THEN 'CONTINENTAL_EUROPE' END,CASE WHEN tier='amateur' THEN 'CENTRAL_EUROPE' END,false,true,'main' FROM qa_new_entrants;
SET LOCAL session_replication_role=origin;
DO $$ DECLARE r record; BEGIN
FOR r IN SELECT * FROM qa_new_entrants LOOP
PERFORM public._apply_new_club_starting_cash_v1(r.club_id);
PERFORM public._apply_new_club_starting_cash_v1(r.club_id);
END LOOP;
END $$;
SET CONSTRAINTS ALL IMMEDIATE;
DO $$ BEGIN
IF EXISTS(SELECT 1 FROM qa_new_entrants n JOIN public.clubs c ON c.id=n.club_id WHERE c.cash_balance IS DISTINCT FROM n.expected) THEN
RAISE EXCEPTION 'Starting capital mismatch: %',(SELECT jsonb_agg(jsonb_build_object('tier',n.tier,'expected',n.expected,'actual',c.cash_balance)) FROM qa_new_entrants n JOIN public.clubs c ON c.id=n.club_id);
END IF;
RAISE NOTICE 'PASS: four new human clubs received exact starting capital once';
END $$;
CREATE TEMP TABLE annual_funding_treasury_before(balance bigint) ON COMMIT DROP;
INSERT INTO annual_funding_treasury_before
SELECT COALESCE(ab.balance,0)
FROM finance.accounts a LEFT JOIN finance.account_balances ab ON ab.account_id=a.id
WHERE a.system_code='TREASURY' AND a.currency='CASH' AND a.kind='main';

DO $$
DECLARE first_result jsonb; second_result jsonb; treasury_id uuid; before_balance bigint; after_balance bigint;
        f record; actual numeric; tx_count integer; lock_count integer;
BEGIN
 SELECT balance INTO STRICT before_balance FROM annual_funding_treasury_before;
 first_result:=private.apply_team_annual_funding_v1(1);
 SET CONSTRAINTS ALL IMMEDIATE;

 IF (first_result->>'new_transactions')::integer<>9 OR (first_result->>'new_cash')::bigint<>6200000 THEN
   RAISE EXCEPTION 'Unexpected first payment result: %',first_result;
 END IF;

 FOR f IN SELECT * FROM annual_funding_fixture LOOP
   SELECT cash_balance INTO STRICT actual FROM public.clubs WHERE id=f.club_id;
   IF actual-f.initial_cash<>f.expected_credit THEN
     RAISE EXCEPTION 'Wrong club cash delta for %: got %, expected %',f.club_id,actual-f.initial_cash,f.expected_credit;
   END IF;
 END LOOP;

 SELECT id INTO STRICT treasury_id FROM finance.accounts WHERE system_code='TREASURY' AND currency='CASH' AND kind='main';
 SELECT COALESCE(balance,0) INTO after_balance FROM finance.account_balances WHERE account_id=treasury_id;
 after_balance:=COALESCE(after_balance,0);
 IF after_balance-before_balance<>-6200000 THEN
   RAISE EXCEPTION 'Wrong treasury delta: got %, expected -6200000',after_balance-before_balance;
 END IF;

 SELECT count(*) INTO tx_count FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 SELECT count(*) INTO lock_count FROM finance.event_locks l
 JOIN finance.transactions t ON t.id=l.transaction_id
 WHERE t.metadata->>'funding_policy_version'='annual_funding_v1';
 IF tx_count<>9 OR lock_count<>9 THEN RAISE EXCEPTION 'Expected 9 transactions and locks, got %, %',tx_count,lock_count; END IF;

 second_result:=private.apply_team_annual_funding_v1(1);
 IF (second_result->>'new_transactions')::integer<>0 OR (second_result->>'new_cash')::bigint<>0 THEN
   RAISE EXCEPTION 'Retry was not idempotent: %',second_result;
 END IF;
 SELECT count(*) INTO tx_count FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 IF tx_count<>9 THEN RAISE EXCEPTION 'Retry created duplicate transactions: %',tx_count; END IF;

 RAISE NOTICE 'PASS: 5 human-owned team ledger credits preserving opening balances, 9 balanced transactions, treasury debit, retry idempotency';
 RAISE NOTICE 'First call: %',first_result;
 RAISE NOTICE 'Second call: %',second_result;
END $$;

DO $$ BEGIN
IF EXISTS(SELECT 1 FROM qa_new_entrants n JOIN public.clubs c ON c.id=n.club_id WHERE c.cash_balance IS DISTINCT FROM n.expected) OR EXISTS(SELECT 1 FROM finance.transactions t JOIN qa_new_entrants n ON t.metadata->>'club_id'=n.club_id::text WHERE t.metadata->>'funding_policy_version'='annual_funding_v1') THEN RAISE EXCEPTION 'New entrant received duplicate annual funding'; END IF;
RAISE NOTICE 'PASS: new entrants excluded from annual funding; starting capital preserved';
END $$;
SELECT 'PASS: actual ledger payment simulation completed; all fixture changes will be rolled back' AS result;
ROLLBACK;
