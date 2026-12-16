\set ON_ERROR_STOP on
SELECT private.assert_fixture(NOT has_table_privilege('authenticated','public.race_team_entries','INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_table_privilege('anon','public.race_team_entries','INSERT,UPDATE,DELETE,TRUNCATE'),'browser direct mutation ACL removed');
SELECT private.assert_fixture(has_table_privilege('authenticated','public.race_team_entries','SELECT') AND has_table_privilege('anon','public.race_team_entries','SELECT') AND has_table_privilege('service_role','public.race_team_entries','INSERT,UPDATE,DELETE'),'browser reads and trusted server writes preserved');
SET ROLE authenticated;
SELECT count(*) AS fixture_visible FROM public.race_team_entries WHERE race_id=md5('access-v2')::uuid \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_visible'::int=6,'authenticated reads still visible under RLS');
-- Even if an ordinary DML grant is accidentally reintroduced later, restrictive
-- RLS policies must continue blocking direct writes. Roll this probe back.
BEGIN;
GRANT INSERT,UPDATE,DELETE ON public.race_team_entries TO authenticated;
SET ROLE authenticated;
DO $probe$ DECLARE n int; BEGIN
 UPDATE public.race_team_entries SET status='withdrawn' WHERE race_id=md5('access-v2')::uuid;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>0 THEN RAISE EXCEPTION 'direct update not blocked'; END IF;
 DELETE FROM public.race_team_entries WHERE race_id=md5('access-v2')::uuid;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>0 THEN RAISE EXCEPTION 'direct delete not blocked'; END IF;
 BEGIN
  INSERT INTO public.race_team_entries(race_id,club_id,status) VALUES(md5('access-legacy')::uuid,md5('access-club2')::uuid,'applied');
  RAISE EXCEPTION 'direct insert not blocked';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RAISE NOTICE 'PASS: restrictive RLS independently blocks direct insert/update/delete even after regrant';
END $probe$;
RESET ROLE;
ROLLBACK;
-- Actual service role retains server authority. No manager can impersonate it.
SET ROLE service_role;
UPDATE public.race_team_entries SET decision_reason='trusted fixture writer' WHERE race_id=md5('access-v2')::uuid AND club_id=md5('access-club2')::uuid;
RESET ROLE;
SELECT private.assert_fixture((SELECT decision_reason='trusted fixture writer' FROM public.race_team_entries WHERE race_id=md5('access-v2')::uuid AND club_id=md5('access-club2')::uuid),'trusted service writer still operates');
SELECT set_config('fixture.uid',md5('access-user1')::uuid::text,false),set_config('fixture.trial','no',false);
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club2')::uuid) AS fixture_cross \gset
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,NULL) AS fixture_own \gset
SELECT public.cancel_race_application_v1(md5('access-legacy')::uuid,md5('access-club1')::uuid) AS fixture_legacy \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_cross'::jsonb->>'error'='club_access_denied' AND (SELECT status='under_review' FROM public.race_team_entries WHERE race_id=md5('access-v2')::uuid AND club_id=md5('access-club2')::uuid),'cross-club cancellation rejected without changing entry');
SELECT private.assert_fixture(:'fixture_own'::jsonb->>'entry_status'='withdrawn','owned pending marked entry may withdraw before close');
SELECT private.assert_fixture(:'fixture_legacy'::jsonb->>'entry_status'='withdrawn','owned legacy application cancellation still works');
SELECT set_config('fixture.uid',md5('access-user2')::uuid::text,false),set_config('fixture.trial','yes',false),set_config('fixture.trial_active','no',false);
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club2')::uuid) AS fixture_expired \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_expired'::jsonb->>'error'='test_account_ineligible_or_expired','expired guest cannot mutate');
SELECT set_config('fixture.trial_active','yes',false);
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club2')::uuid) AS fixture_guest \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_guest'::jsonb->>'entry_status'='withdrawn','active owned guest retains authenticated RPC access (fixture lifecycle)');
SELECT set_config('fixture.trial','no',false),set_config('fixture.uid',md5('access-user6')::uuid::text,false);
UPDATE private.fixture_clock SET now_game='2000-05-06 00:00+00';
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club6')::uuid) AS fixture_closed \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_closed'::jsonb->>'error'='applications_closed','pending cancellation rejected at exact application close');
SELECT set_config('fixture.uid',md5('access-user3')::uuid::text,false);
UPDATE private.fixture_clock SET now_game='2000-05-19 14:29:59+00';
SET TIME ZONE 'Pacific/Honolulu';
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club3')::uuid) AS fixture_before \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_before'::jsonb->>'entry_status'='withdrawn','accepted withdrawal before rider lock retains legacy behavior');
SELECT set_config('fixture.uid',md5('access-user4')::uuid::text,false);
UPDATE private.fixture_clock SET now_game='2000-05-19 14:30:00+00';
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club4')::uuid) AS fixture_locked \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_locked'::jsonb->>'error'='race_locked' AND (SELECT status='accepted' FROM public.race_team_entries WHERE race_id=md5('access-v2')::uuid AND club_id=md5('access-club4')::uuid),'exact UTC lock protects accepted entry even in different timezone');
SELECT set_config('fixture.uid',md5('access-user5')::uuid::text,false);
UPDATE private.fixture_clock SET now_game='2000-05-19 14:00:00+00';
INSERT INTO public.race_preparations(id,race_id,club_id,participating_club_id,status,startlist_status,finance_transaction_id) VALUES(md5('access-financially-final')::uuid,md5('access-v2')::uuid,md5('access-club5')::uuid,md5('access-club5')::uuid,'submitted','submitted',md5('access-receipt')::uuid);
SET ROLE authenticated;
SELECT public.cancel_race_application_v1(md5('access-v2')::uuid,md5('access-club5')::uuid) AS fixture_financial \gset
RESET ROLE;
SELECT private.assert_fixture(:'fixture_financial'::jsonb->>'error'='race_locked','financially finalized preparation cannot be cancelled');
SELECT private.assert_fixture(NOT has_function_privilege('anon','public.cancel_race_application_v1(uuid,uuid)','EXECUTE') AND has_function_privilege('authenticated','public.cancel_race_application_v1(uuid,uuid)','EXECUTE'),'cancellation RPC rejects anonymous role while preserving signed-in access');
