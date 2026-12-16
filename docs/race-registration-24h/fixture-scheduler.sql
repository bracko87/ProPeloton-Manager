-- Actual automatic scheduler tests on synthetic races only.
\set ON_ERROR_STOP on
SET TIME ZONE 'Pacific/Honolulu';
SELECT set_config('request.jwt.claim.role','service_role',false),set_config('fixture.uid','',false);
-- Exclude unrelated fixtures from scheduler scans without changing their assertions.
UPDATE public.races SET status='completed' WHERE status IN ('scheduled','active');
UPDATE public.race_team_entries SET missed_startlist_at=now() WHERE status IN ('accepted','confirmed') AND race_id NOT IN (SELECT id FROM public.races WHERE status='scheduled');
UPDATE private.fixture_clock SET now_game='2000-03-01 00:00+00';
INSERT INTO public.races(id,name,category,start_date,end_date,planned_start_hour_number,planned_start_minute)
 VALUES('00000000-0000-0000-0000-000000000008','Automatic lineup fixture','2.1','2000-04-20','2000-04-20',14,30);
INSERT INTO public.race_stages(race_id,stage_date,planned_start_hour_number,planned_start_minute) VALUES('00000000-0000-0000-0000-000000000008','2000-04-20',14,30);
INSERT INTO public.race_entry_rules(race_id,applications_open_game_date,applications_close_game_date,applications_status)
 VALUES('00000000-0000-0000-0000-000000000008','2000-02-20','2000-04-13','not_open');
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000008')->>'enabled')::boolean,'scheduler race opted in');
-- Six independent squads: complete draft, partial draft, no draft, insufficient riders,
-- rejected funds, and a complete saved draft containing an unavailable rider.
INSERT INTO public.clubs(id,owner_user_id,name,club_tier,country_code)
 SELECT md5('schedclub'||n)::uuid,md5('scheduser'||n)::uuid,'Scheduler fixture '||n,'worldteam','DE' FROM generate_series(1,6) n;
INSERT INTO public.race_team_entries(race_id,club_id,participating_club_id,status,acceptance_score)
 SELECT '00000000-0000-0000-0000-000000000008',md5('schedclub'||n)::uuid,md5('schedclub'||n)::uuid,'accepted',100-n FROM generate_series(1,6) n;
INSERT INTO public.riders(id,first_name,last_name,age,overall,country_code)
 SELECT md5('schedrider'||n||'-'||k)::uuid,'Fixture','Rider '||k,25,70,'DE' FROM generate_series(1,6) n CROSS JOIN generate_series(1,4) k;
INSERT INTO public.club_riders SELECT md5('schedclub'||n)::uuid,md5('schedrider'||n||'-'||k)::uuid FROM generate_series(1,6) n CROSS JOIN generate_series(1,4) k;
-- Clubs 2 and 6 have exactly two eligible riders: saved captain and eligible replacement.
UPDATE public.riders SET availability_status='injured' WHERE id IN (md5('schedrider2-3')::uuid,md5('schedrider6-2')::uuid);
INSERT INTO public.rider_health_cases VALUES(md5('schedrider2-4')::uuid,'active',true),(md5('schedrider6-4')::uuid,'recovering',true);
UPDATE public.riders SET unavailable_until='2000-04-20' WHERE id IN (md5('schedrider4-2')::uuid,md5('schedrider4-3')::uuid,md5('schedrider4-4')::uuid);
INSERT INTO public.race_preparations(id,race_id,club_id,participating_club_id,race_team_entry_id,setup_window_opens_on,rider_submission_deadline_on)
 SELECT md5('schedprep'||n)::uuid,e.race_id,e.club_id,e.participating_club_id,e.id,'2000-04-06','2000-04-19' FROM generate_series(1,6) n JOIN public.race_team_entries e ON e.club_id=md5('schedclub'||n)::uuid WHERE n IN (1,2,5,6);
INSERT INTO public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role)
 SELECT md5('schedprep'||n)::uuid,md5('schedrider'||n||'-'||k)::uuid,k,CASE WHEN k=1 THEN 'team_leader' ELSE 'selected' END FROM generate_series(1,6) n CROSS JOIN generate_series(1,2) k WHERE n IN (1,5,6) OR (n=2 AND k=1);
SELECT public.finance_get_or_create_club_account(md5('schedclub'||n)::uuid,'CASH','main') FROM generate_series(1,6) n;
INSERT INTO finance.account_balances(account_id,balance)
 SELECT a.id,CASE WHEN a.club_id=md5('schedclub5')::uuid THEN 100 ELSE 5000 END FROM finance.accounts a WHERE a.club_id IN (SELECT md5('schedclub'||n)::uuid FROM generate_series(1,6) n);
SELECT private.registration_v2_stage_shells(md5('schedprep1')::uuid,'00000000-0000-0000-0000-000000000008');
UPDATE public.race_stage_plans SET team_strategy='attack',rider_roles_json=jsonb_build_object(md5('schedrider1-1')::uuid::text,'leader') WHERE race_preparation_id=md5('schedprep1')::uuid;
UPDATE private.fixture_clock SET now_game='2000-04-19 14:29+00';
SELECT private.assert_fixture((private.complete_regular_race_lineup_v1((SELECT id FROM public.race_team_entries WHERE club_id=md5('schedclub1')::uuid))->>'mode')='registration_v2_not_due_or_started','direct helper blocked before exact cutoff');
SELECT public.process_due_race_startlist_deadlines_v1();
SELECT private.assert_fixture((SELECT count(*)=0 FROM public.race_preparations WHERE race_id='00000000-0000-0000-0000-000000000008' AND status='submitted'),'scheduler leaves all drafts editable one minute before lock');
SELECT private.assert_fixture((SELECT count(*)=6 FROM public.notifications WHERE payload_json->>'event_type'='automatic_lineup_reminder' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000008'),'deadline reminders sent to all six accepted clubs');
-- Actual scheduler delayed until next calendar day but before race start.
UPDATE private.fixture_clock SET now_game='2000-04-20 00:01+00';
CREATE TEMP TABLE fixture_scheduler_results(result jsonb);
-- Execute the nonempty batch under the actual production API role, not just a JWT claim.
SET ROLE service_role;
SELECT public.process_due_race_startlist_deadlines_v1() AS fixture_batch_result \gset
RESET ROLE;
INSERT INTO fixture_scheduler_results VALUES (:'fixture_batch_result'::jsonb);
SELECT result FROM fixture_scheduler_results;
SELECT private.assert_fixture((SELECT jsonb_array_length(result->'processed')=5 AND jsonb_array_length(result->'failed')=1 FROM fixture_scheduler_results),'five entries processed and one finance failure reported');
SELECT private.assert_fixture((SELECT count(*)=4 FROM public.race_preparations WHERE race_id='00000000-0000-0000-0000-000000000008' AND status='submitted'),'four eligible clubs submitted after midnight');
SELECT private.assert_fixture((SELECT metadata->>'automatic_riders_added'='0' AND metadata->>'manager_riders_retained'='2' FROM public.race_preparations WHERE id=md5('schedprep1')::uuid),'complete valid manager lineup preserved exactly');
SELECT private.assert_fixture((SELECT team_strategy='attack' FROM public.race_stage_plans WHERE race_preparation_id=md5('schedprep1')::uuid AND stage_number=1),'automatic scheduler preserves saved stage tactics');
SELECT private.assert_fixture((SELECT count(*)=2 FROM public.race_preparation_riders WHERE race_preparation_id=md5('schedprep2')::uuid AND rider_id IN (md5('schedrider2-1')::uuid,md5('schedrider2-2')::uuid)),'partial draft retains saved rider and adds only eligible rider');
SELECT private.assert_fixture((SELECT count(*)=2 FROM public.race_preparation_riders pr JOIN public.race_preparations p ON p.id=pr.race_preparation_id WHERE p.race_id='00000000-0000-0000-0000-000000000008' AND p.club_id=md5('schedclub3')::uuid),'no draft creates minimum eligible lineup');
SELECT private.assert_fixture((SELECT status='withdrawn' AND missed_startlist_at IS NOT NULL FROM public.race_team_entries WHERE club_id=md5('schedclub4')::uuid),'insufficient eligible riders withdraw without penalty');
SELECT private.assert_fixture((SELECT count(*)=0 FROM finance.transactions WHERE metadata->>'club_id'=md5('schedclub4')::uuid::text),'withdrawn club has no expense');
SELECT private.assert_fixture((SELECT count(*)=2 FROM public.race_preparation_riders WHERE race_preparation_id=md5('schedprep6')::uuid AND rider_id IN (md5('schedrider6-1')::uuid,md5('schedrider6-3')::uuid)),'injured rider replaced without losing valid captain');
SELECT private.assert_fixture((SELECT status='draft' AND finance_transaction_id IS NULL FROM public.race_preparations WHERE id=md5('schedprep5')::uuid),'failed finance leaves saved draft for retry');
SELECT private.assert_fixture((SELECT count(*)=4 FROM finance.transactions WHERE metadata->>'race_id'='00000000-0000-0000-0000-000000000008'),'four submissions produce four transactions');
SELECT private.assert_fixture((SELECT count(*)=8 FROM public.race_participant_riders WHERE race_id='00000000-0000-0000-0000-000000000008'),'engine-facing snapshot contains exactly eight eligible riders');
SELECT private.assert_fixture((SELECT count(*)=4 FROM public.race_participant_teams WHERE race_id='00000000-0000-0000-0000-000000000008'),'engine-facing snapshot contains four teams');
SELECT private.assert_fixture((SELECT count(*)=4 FROM public.notifications WHERE payload_json->>'event_type'='automatic_lineup_submitted' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000008'),'four automatic completion notifications');
SELECT private.assert_fixture((SELECT count(*)=1 FROM public.notifications WHERE payload_json->>'event_type'='automatic_lineup_withdrawn' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000008'),'one no-penalty withdrawal notification');
-- Replay the same scheduler tick. Failed finance remains retriable; successful plans are not charged twice.
SELECT public.process_due_race_startlist_deadlines_v1();
SELECT private.assert_fixture((SELECT count(*)=4 FROM finance.transactions WHERE metadata->>'race_id'='00000000-0000-0000-0000-000000000008'),'repeated scheduler tick cannot charge again');
SELECT private.assert_fixture((SELECT count(*)=8 FROM public.race_participant_riders WHERE race_id='00000000-0000-0000-0000-000000000008'),'repeated scheduler tick cannot duplicate riders');
UPDATE finance.account_balances SET balance=5000 WHERE account_id=(SELECT id FROM finance.accounts WHERE club_id=md5('schedclub5')::uuid);
SELECT public.process_due_race_startlist_deadlines_v1();
SELECT private.assert_fixture((SELECT status='submitted' AND finance_transaction_id IS NOT NULL FROM public.race_preparations WHERE id=md5('schedprep5')::uuid),'previous failed draft finalizes after funds restored before start');
SELECT private.assert_fixture((SELECT count(*)=5 FROM finance.transactions WHERE metadata->>'race_id'='00000000-0000-0000-0000-000000000008'),'retry charges previously failed club exactly once');
SELECT private.assert_fixture((SELECT count(*)=10 FROM public.race_participant_riders WHERE race_id='00000000-0000-0000-0000-000000000008'),'five complete lineups synchronized');
UPDATE private.fixture_clock SET now_game='2000-04-20 14:30+00';
SELECT private.assert_fixture((private.complete_regular_race_lineup_v1((SELECT id FROM public.race_team_entries WHERE club_id=md5('schedclub1')::uuid))->>'mode')='registration_v2_not_due_or_started','direct helper blocked at race start');
SELECT private.assert_fixture(NOT has_function_privilege('authenticated','public.process_due_race_startlist_deadlines_v1()','execute') AND NOT has_function_privilege('anon','private.complete_regular_race_lineup_v1(uuid)','execute'),'scheduler functions inaccessible to browser roles');

-- Match live schema ACL: service_role must use the existing public definer entrypoint,
-- rather than having access to arbitrary private schema objects.
SELECT private.assert_fixture(NOT has_schema_privilege('service_role','private','USAGE'),'service role has no private schema usage');
SELECT private.assert_fixture(NOT has_function_privilege('service_role','private.registration_v2_enable_race(uuid)','execute'),'private activation helper not exposed to service role');
SELECT private.assert_fixture(NOT has_function_privilege('service_role','private.registration_v2_due_notices()','execute'),'private notice helper not exposed to service role');
BEGIN;
SET LOCAL ROLE service_role;
DO $role_test$
DECLARE result jsonb;
BEGIN
  BEGIN
    PERFORM private.registration_v2_enable_race('00000000-0000-0000-0000-000000000008');
    RAISE EXCEPTION 'Unexpected private function access';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: actual service role denied direct private helper invocation';
  END;
  result:=public.process_due_race_startlist_deadlines_v1();
  IF coalesce((result->>'success')::boolean,false) IS NOT TRUE OR jsonb_array_length(result->'failed')<>0 THEN
    RAISE EXCEPTION 'Service role scheduler invocation failed: %',result;
  END IF;
  RAISE NOTICE 'PASS: actual service role invokes public definer scheduler without private schema usage';
END $role_test$;
ROLLBACK;
BEGIN;
SET LOCAL ROLE authenticated;
DO $role_test$
BEGIN
  BEGIN
    PERFORM public.process_due_race_startlist_deadlines_v1();
    RAISE EXCEPTION 'Unexpected browser scheduler access';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: actual authenticated role denied scheduler invocation';
  END;
END $role_test$;
ROLLBACK;
