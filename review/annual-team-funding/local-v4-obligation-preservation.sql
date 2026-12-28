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
-- Atomic season-wide completion marker; no recalculation after successful payment.
-- Atomic season-wide completion marker; no recalculation after successful payment.
CREATE TABLE IF NOT EXISTS private.team_annual_funding_completion_v1 (
 target_season integer PRIMARY KEY CHECK(target_season>=2),
 source_season integer NOT NULL CHECK(source_season=target_season-1),
 timeline_id uuid NOT NULL,
 paid_cash bigint NOT NULL CHECK(paid_cash>=0),
 paid_transactions integer NOT NULL CHECK(paid_transactions>=0),
 completed_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON private.team_annual_funding_completion_v1 FROM PUBLIC,anon,authenticated;
-- Review only. Uses the verified finance ledger schema. Not a production migration.
CREATE OR REPLACE FUNCTION private.apply_team_annual_funding_v1(p_source_season integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 target integer := p_source_season+1;
 r record; a record; item record;
 treasury uuid; account uuid; tx uuid; ref uuid;
 paid bigint:=0; count_paid integer:=0;
 timeline uuid;
 transition_id uuid;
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
 IF EXISTS (SELECT 1 FROM private.team_annual_funding_completion_v1 m WHERE m.target_season=target) THEN
   RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',0,'new_cash',0,'already_completed',true);
 END IF;
 SELECT id INTO STRICT transition_id FROM public.season_transition_runs_v1 WHERE timeline_id=timeline AND source_season=p_source_season AND target_season=target AND status='completed';
 SELECT id INTO STRICT treasury FROM finance.accounts
 WHERE system_code='TREASURY' AND currency='CASH' AND kind='main';
 FOR r IN
   SELECT s.club_id,s.club_tier source_tier,c.club_tier::text target_tier,s.final_position, s.division source_division, s.tier3_division source_tier3_division
   FROM public.team_ranking_season_snapshots s
   JOIN public.clubs c ON c.id=s.club_id
   WHERE s.season_number=p_source_season AND c.deleted_at IS NULL
     AND c.is_active AND c.club_type='main' AND c.tier3_division IS DISTINCT FROM 'ai_pool'
   ORDER BY s.club_id
 LOOP
   IF r.source_division='ai_pool' OR r.source_tier3_division='ai_pool' OR (r.source_tier<>r.target_tier AND NOT EXISTS (
     SELECT 1 FROM public.competition_transition_movements_v1 m WHERE m.transition_run_id=transition_id AND m.club_id=r.club_id AND m.source_season=p_source_season AND m.target_season=target AND m.phase='sporting' AND m.movement_type IN ('direct_promotion','playoff_promotion') AND m.source_tier=r.source_tier AND m.target_tier=r.target_tier
   )) THEN
     SELECT x.base_funding,0::bigint position_bonus,0::bigint promotion_reward INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.target_tier,r.target_tier,1) x;
   ELSE
     SELECT * INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.source_tier,r.target_tier,r.final_position);
   END IF;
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
 INSERT INTO private.team_annual_funding_completion_v1(target_season,source_season,timeline_id,paid_cash,paid_transactions)
 VALUES(target,p_source_season,timeline,paid,count_paid);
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
 ('Annual Funding QA Promoted','proteam','worldteam',1,1500000::bigint,'annual-funding-qa-promoted'),
 ('Annual Funding QA Relegated','worldteam','proteam',1,1000000::bigint,'annual-funding-qa-relegated'),
 ('Annual Funding QA Continental','continental','continental',1,900000::bigint,'annual-funding-qa-continental'),
 ('Annual Funding QA Amateur','amateur','amateur',1,500000::bigint,'annual-funding-qa-amateur'),
 ('Annual Funding QA Reserve','continental','continental',1,0::bigint,'ai_pool')
), inserted AS (
 INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
 SELECT name,'QX','#123456','#654321','annual-funding-qa/fixture.svg',target_tier::public.club_tier,
   CASE WHEN target_tier='proteam' THEN 'PRO_EAST' END,
   CASE WHEN division='ai_pool' THEN 'ai_pool' WHEN target_tier='continental' THEN 'CONTINENTAL_EUROPE' END,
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
CREATE TEMP TABLE qa_owners ON COMMIT DROP AS SELECT club_id,gen_random_uuid() owner_id,row_number() over(order by club_id) n FROM annual_funding_fixture WHERE division<>'ai_pool';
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
SELECT 1,f.division,f.club_id,c.name,'QX',f.source_tier,1000,f.final_position,(f.division='ai_pool'),true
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

-- Synthetic existing obligations, not a loan issuance test.
INSERT INTO finance.emergency_loans(club_id,rescue_number,issued_game_date,first_due_game_date,final_due_game_date,idempotency_key)
SELECT club_id,1,DATE '2000-12-25',DATE '2001-01-01',DATE '2001-01-29','qa-loan:'||club_id FROM annual_funding_fixture WHERE division<>'ai_pool';
CREATE TEMP TABLE qa_loan_before AS SELECT * FROM finance.emergency_loans;
INSERT INTO public.club_sponsors(club_id,name,monthly_amount,status,is_main,started_at,ends_at,season_number,sponsor_kind,guaranteed_amount,signed_game_month,coverage_months,proration_factor,full_season_guaranteed_amount)
SELECT club_id,'QA existing sponsor',10000,'active',true,DATE '2000-01-01',DATE '2000-12-31',1,'main',120000,1,12,1,120000 FROM annual_funding_fixture WHERE division<>'ai_pool';
CREATE TEMP TABLE qa_sponsor_before AS SELECT * FROM public.club_sponsors;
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
 BEGIN
   PERFORM private.apply_team_annual_funding_v1(1);
   RAISE EXCEPTION 'QA forced rollback' USING ERRCODE='P7777';
 EXCEPTION WHEN SQLSTATE 'P7777' THEN NULL;
 END;
 IF EXISTS(SELECT 1 FROM private.team_annual_funding_completion_v1 WHERE target_season=2) OR EXISTS(SELECT 1 FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1') THEN RAISE EXCEPTION 'Rollback leaked annual funding'; END IF;
 RAISE NOTICE 'PASS: aborted payment and completion marker rolled back';
 first_result:=private.apply_team_annual_funding_v1(1);
 SET CONSTRAINTS ALL IMMEDIATE;

 IF (first_result->>'new_transactions')::integer<>8 OR (first_result->>'new_cash')::bigint<>5900000 THEN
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
 IF after_balance-before_balance<>-5900000 THEN
   RAISE EXCEPTION 'Wrong treasury delta: got %, expected -5900000',after_balance-before_balance;
 END IF;

 SELECT count(*) INTO tx_count FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 SELECT count(*) INTO lock_count FROM finance.event_locks l
 JOIN finance.transactions t ON t.id=l.transaction_id
 WHERE t.metadata->>'funding_policy_version'='annual_funding_v1';
 IF tx_count<>8 OR lock_count<>8 THEN RAISE EXCEPTION 'Expected 8 transactions and locks, got %, %',tx_count,lock_count; END IF;

 second_result:=private.apply_team_annual_funding_v1(1);
 IF (second_result->>'new_transactions')::integer<>0 OR (second_result->>'new_cash')::bigint<>0 THEN
   RAISE EXCEPTION 'Retry was not idempotent: %',second_result;
 END IF;
 SELECT count(*) INTO tx_count FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 IF tx_count<>8 THEN RAISE EXCEPTION 'Retry created duplicate transactions: %',tx_count; END IF;

 RAISE NOTICE 'PASS: 5 human-owned teams and retained AI reserve, administrative promotion base only, opening balances preserved, 8 transactions, treasury debit and retry';
 RAISE NOTICE 'First call: %',first_result;
 RAISE NOTICE 'Second call: %',second_result;
END $$;

SELECT 'PASS: actual ledger payment simulation completed; all fixture changes will be rolled back' AS result;
-- Change a previously paid team's tier using fixture-only trigger bypass.
SET LOCAL session_replication_role=replica;
UPDATE public.clubs c SET club_tier='continental',tier3_division='CONTINENTAL_EUROPE',amateur_division=NULL FROM annual_funding_fixture f WHERE c.id=f.club_id AND f.source_tier='amateur';
SET LOCAL session_replication_role=origin;
DO $$ DECLARE r jsonb; BEGIN
 IF NOT EXISTS(SELECT 1 FROM annual_funding_fixture f JOIN public.clubs c ON c.id=f.club_id WHERE f.source_tier='amateur' AND c.club_tier::text='continental') THEN RAISE EXCEPTION 'Fixture tier change missing'; END IF;
 r:=private.apply_team_annual_funding_v1(1);
 IF (r->>'already_completed')::boolean IS DISTINCT FROM true OR (r->>'new_cash')::bigint<>0 OR (r->>'new_transactions')::int<>0 THEN RAISE EXCEPTION 'Changed tier replay failed: %',r; END IF;
 IF (SELECT count(*) FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1')<>8 OR EXISTS(SELECT 1 FROM annual_funding_fixture f JOIN public.clubs c ON c.id=f.club_id WHERE c.cash_balance<>f.initial_cash+f.expected_credit) THEN RAISE EXCEPTION 'Replay changed financial state'; END IF;
 RAISE NOTICE 'PASS: subsequent tier change cannot generate additional annual payments';
END $$;
DO $$ BEGIN
IF (SELECT count(*) FROM qa_loan_before)<>5 OR (SELECT count(*) FROM qa_sponsor_before)<>5 THEN RAISE EXCEPTION 'Missing obligation fixtures'; END IF;
IF EXISTS((SELECT * FROM finance.emergency_loans EXCEPT SELECT * FROM qa_loan_before) UNION ALL (SELECT * FROM qa_loan_before EXCEPT SELECT * FROM finance.emergency_loans)) THEN RAISE EXCEPTION 'Loan state changed'; END IF;
IF EXISTS((SELECT * FROM public.club_sponsors EXCEPT SELECT * FROM qa_sponsor_before) UNION ALL (SELECT * FROM qa_sponsor_before EXCEPT SELECT * FROM public.club_sponsors)) THEN RAISE EXCEPTION 'Sponsor contract state changed'; END IF;
RAISE NOTICE 'PASS: five existing loan and sponsor contract rows preserved exactly by annual funding and replay';
END $$;
ROLLBACK;
