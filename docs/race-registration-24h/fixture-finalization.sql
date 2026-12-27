-- Runs after fixture-integration.sql and fixture-finalization-schema.sql.
-- All entities, money, vehicles and riders below are synthetic.
\set ON_ERROR_STOP on
SET TIME ZONE 'Pacific/Honolulu';
UPDATE private.fixture_clock SET now_game='2000-02-20 00:01+00';
UPDATE public.races SET status='scheduled' WHERE id='00000000-0000-0000-0000-000000000001';
-- Accepted fixture clubs 1, 2, 3 and 4 each have a separate preparation.
INSERT INTO public.race_preparations(id,race_id,club_id,participating_club_id,setup_window_opens_on)
 SELECT md5('prep'||n)::uuid,'00000000-0000-0000-0000-000000000001',md5('club'||n)::uuid,md5('club'||n)::uuid,'2000-02-06' FROM generate_series(1,4) n;
INSERT INTO public.riders(id,first_name,last_name,age,overall,country_code)
 SELECT md5('rider'||n||'-'||k)::uuid,'Fixture','Rider '||k,25,70,'DE' FROM generate_series(1,4) n CROSS JOIN generate_series(1,2) k;
INSERT INTO public.club_riders SELECT md5('club'||n)::uuid,md5('rider'||n||'-'||k)::uuid FROM generate_series(1,4) n CROSS JOIN generate_series(1,2) k;
INSERT INTO public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role)
 SELECT md5('prep'||n)::uuid,md5('rider'||n||'-'||k)::uuid,k,CASE WHEN k=1 THEN 'team_leader' ELSE 'selected' END FROM generate_series(1,4) n CROSS JOIN generate_series(1,2) k;
INSERT INTO public.club_team_buses(id,club_id) SELECT md5('bus'||n)::uuid,md5('club'||n)::uuid FROM generate_series(1,4) n;
INSERT INTO public.race_preparation_assets(race_preparation_id,asset_key,asset_slot_key,asset_id) SELECT md5('prep'||n)::uuid,'team_bus','team_bus',md5('bus'||n)::uuid FROM generate_series(1,4) n;
INSERT INTO public.club_race_supplies(club_id,supply_key,quantity_available) SELECT md5('club'||n)::uuid,'water',10 FROM generate_series(1,4) n;
INSERT INTO public.race_preparation_supplies SELECT md5('prep'||n)::uuid,'water',3 FROM generate_series(1,4) n;
SELECT public.finance_get_or_create_club_account(md5('club'||n)::uuid,'CASH','main') FROM generate_series(1,4) n;
INSERT INTO finance.account_balances(account_id,balance) SELECT id,CASE WHEN club_id=md5('club4')::uuid THEN 100 ELSE 5000 END FROM finance.accounts WHERE club_id IS NOT NULL;
-- Create a saved tactic with one stale rider key. Keep the two current riders.
SELECT private.registration_v2_stage_shells(md5('prep1')::uuid,'00000000-0000-0000-0000-000000000001');
UPDATE public.race_stage_plans SET team_strategy='attack',rider_roles_json=jsonb_build_object(md5('rider1-1')::uuid::text,'leader',md5('obsolete-rider')::uuid::text,'helper') WHERE race_preparation_id=md5('prep1')::uuid;
CREATE FUNCTION private.fixture_submit(n int) RETURNS jsonb LANGUAGE sql AS $$ SELECT public.submit_race_preparation_v1('00000000-0000-0000-0000-000000000001',md5('club'||n)::uuid,'auto-deadline-finalise-'||md5('prep'||n)::uuid::text) $$;
CREATE FUNCTION private.fixture_expect_rejection(n int,pattern text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 BEGIN PERFORM private.fixture_submit(n); EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE pattern THEN RAISE; END IF; RETURN; END;
 RAISE EXCEPTION 'Expected rejection for fixture club %',n;
 END $$;
SELECT set_config('request.jwt.claim.role','authenticated',false),set_config('fixture.uid',md5('user1')::uuid::text,false);
SELECT private.fixture_expect_rejection(1,'%only the automatic scheduler%');
SELECT private.assert_fixture((SELECT count(*)=0 FROM finance.transactions),'manager cannot submit using scheduler key');
SELECT set_config('request.jwt.claim.role','service_role',false),set_config('fixture.uid','',false);
SELECT private.assert_fixture((private.fixture_submit(1)->>'success')::boolean,'actual submit succeeds after midnight');
SELECT private.assert_fixture((SELECT status='submitted' AND startlist_status='submitted' AND total_cost_cash=1250 AND finance_transaction_id IS NOT NULL FROM public.race_preparations WHERE id=md5('prep1')::uuid),'submitted record has real transaction receipt');
SELECT private.assert_fixture((SELECT count(*)=1 FROM finance.transactions WHERE type='race_preparation_cost'),'one actual financial transaction');
SELECT private.assert_fixture((SELECT count(*)=2 AND sum(amount)=0 FROM finance.entries),'balanced ledger debit and credit');
SELECT private.assert_fixture((SELECT b.balance=3750 FROM finance.account_balances b JOIN finance.accounts a ON a.id=b.account_id WHERE a.club_id=md5('club1')::uuid),'cash charged exactly 1250');
SELECT private.assert_fixture((SELECT quantity_available=7 FROM public.club_race_supplies WHERE club_id=md5('club1')::uuid AND supply_key='water'),'supplies deducted once');
SELECT private.assert_fixture((SELECT assignment_locked AND current_assignment_id=md5('prep1')::uuid FROM public.club_team_buses WHERE id=md5('bus1')::uuid),'bus locked to correct race preparation');
SELECT private.assert_fixture((SELECT team_strategy='attack' AND rider_roles_json ? (md5('rider1-1')::uuid::text) AND NOT (rider_roles_json ? (md5('obsolete-rider')::uuid::text)) FROM public.race_stage_plans WHERE race_preparation_id=md5('prep1')::uuid AND stage_number=1),'saved tactics retained and removed rider key pruned');
SELECT private.fixture_expect_rejection(1,'%cannot be submitted because status%');
SELECT private.assert_fixture((SELECT count(*)=1 FROM finance.transactions),'retry cannot charge again');
SELECT private.assert_fixture((SELECT quantity_available=7 FROM public.club_race_supplies WHERE club_id=md5('club1')::uuid),'retry cannot deduct supplies again');
SELECT private.assert_fixture((public.sync_submitted_race_preparation_to_participants_v1(md5('prep1')::uuid)->>'success')::boolean,'actual participant sync succeeds');
SELECT public.sync_submitted_race_preparation_to_participants_v1(md5('prep1')::uuid);
SELECT private.assert_fixture((SELECT count(*)=2 FROM public.race_participant_riders WHERE team_id=md5('club1')::uuid),'participant sync retry preserves exactly two riders');
SELECT private.assert_fixture((SELECT count(*)=1 FROM public.race_participant_teams WHERE team_id=md5('club1')::uuid),'participant sync retry preserves one team');
-- A vehicle already reserved for another race must not be stolen.
UPDATE public.club_team_buses SET status='assigned',current_assignment_type='race_preparation',current_assignment_id=md5('other-prep')::uuid,assignment_locked=true WHERE id=md5('bus2')::uuid;
SELECT private.fixture_expect_rejection(2,'%Could not lock asset%');
SELECT private.assert_fixture((SELECT current_assignment_id=md5('other-prep')::uuid FROM public.club_team_buses WHERE id=md5('bus2')::uuid),'other race vehicle reservation preserved');
-- Insufficient supply and cash must roll back earlier writes.
UPDATE public.club_race_supplies SET quantity_available=1 WHERE club_id=md5('club3')::uuid;
SELECT private.fixture_expect_rejection(3,'%Could not reserve supply%');
SELECT private.assert_fixture((SELECT status='available' AND NOT assignment_locked FROM public.club_team_buses WHERE id=md5('bus3')::uuid),'supply failure rolls back asset lock');
SELECT private.fixture_expect_rejection(4,'%Insufficient funds%');
SELECT private.assert_fixture((SELECT status='available' AND NOT assignment_locked FROM public.club_team_buses WHERE id=md5('bus4')::uuid),'finance failure rolls back asset lock');
SELECT private.assert_fixture((SELECT quantity_available=10 FROM public.club_race_supplies WHERE club_id=md5('club4')::uuid),'finance failure rolls back supply deduction');
SELECT private.assert_fixture((SELECT count(*)=1 FROM finance.transactions),'failed submissions leave no additional ledger transaction');
SELECT private.assert_fixture((SELECT count(*)=3 FROM public.race_preparations WHERE status='draft'),'failed preparations remain drafts for safe retry');
