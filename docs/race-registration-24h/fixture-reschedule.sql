\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';
INSERT INTO public.notification_types(code,name,source,preference_group) VALUES('RACE_APPLICATION_RULE_CHANGE','Race rule change','game','raceApplicationResults') ON CONFLICT(code) DO NOTHING;
UPDATE private.fixture_clock SET now_game='2000-05-01 10:00+00';
INSERT INTO public.races(id,name,category,start_date,end_date,planned_start_hour_number,planned_start_minute)
VALUES(md5('reschedule-v2')::uuid,'Reschedule fixture','1.1','2000-07-20','2000-07-20',14,30),
(md5('reschedule-legacy')::uuid,'Legacy reschedule fixture','1.1','2000-07-20','2000-07-20',14,30);
INSERT INTO public.race_stages(race_id,stage_date,planned_start_hour_number,planned_start_minute)
SELECT id,start_date,14,30 FROM public.races WHERE id IN (md5('reschedule-v2')::uuid,md5('reschedule-legacy')::uuid);
INSERT INTO public.race_entry_rules(race_id,applications_open_game_date,applications_close_game_date,applications_status)
SELECT id,'2000-06-20','2000-07-13','not_open' FROM public.races WHERE id IN (md5('reschedule-v2')::uuid,md5('reschedule-legacy')::uuid);
SELECT private.assert_fixture((private.registration_v2_enable_race(md5('reschedule-v2')::uuid)->>'enabled')::boolean,'reschedule fixture opted in');
BEGIN;
UPDATE public.races SET start_date='2000-07-25',end_date='2000-07-25' WHERE id=md5('reschedule-v2')::uuid;
UPDATE public.race_stages SET stage_date='2000-07-25' WHERE race_id=md5('reschedule-v2')::uuid;
COMMIT;
SELECT private.assert_fixture((SELECT applications_open_game_date='2000-06-25' AND applications_close_game_date='2000-07-11' AND rider_submission_deadline_game_at='2000-07-24 14:30' AND metadata#>>'{registration_v2,preliminary_game_at}'='2000-07-04T00:00:00' FROM public.race_entry_rules WHERE race_id=md5('reschedule-v2')::uuid),'unopened date move recomputes 30/21/14/1 after transaction propagation');
UPDATE private.fixture_clock SET now_game='2000-06-26 10:00+00';
UPDATE public.race_entry_rules SET applications_status='open' WHERE race_id=md5('reschedule-v2')::uuid;
UPDATE public.race_stages SET planned_start_hour_number=17 WHERE race_id=md5('reschedule-v2')::uuid;
SELECT private.assert_fixture((SELECT rider_submission_deadline_game_at='2000-07-24 17:30' AND applications_open_game_date='2000-06-25' AND applications_close_game_date='2000-07-11' FROM public.race_entry_rules WHERE race_id=md5('reschedule-v2')::uuid),'same-day start change moves exact lock without changing open dates');
INSERT INTO public.race_team_entries(race_id,club_id,participating_club_id,status) VALUES(md5('reschedule-v2')::uuid,md5('access-club4')::uuid,md5('access-club4')::uuid,'accepted');
UPDATE public.race_entry_rules SET applications_status='closed' WHERE race_id=md5('reschedule-v2')::uuid;
UPDATE private.fixture_clock SET now_game='2000-07-24 17:29+00';
DO $t$ BEGIN
 BEGIN
  UPDATE public.race_stages SET planned_start_hour_number=16 WHERE race_id=md5('reschedule-v2')::uuid;
  SET CONSTRAINTS ALL IMMEDIATE;
  RAISE EXCEPTION 'fixture expected retroactive lock rejection';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%retroactively lock%' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: unsafe earlier start rolls back rather than retroactively locking';
END $t$;
SELECT private.assert_fixture((SELECT planned_start_hour_number=17 FROM public.race_stages WHERE race_id=md5('reschedule-v2')::uuid),'rejected reschedule preserves stage start');
UPDATE private.fixture_clock SET now_game='2000-07-24 17:30+00';
UPDATE public.race_stages SET planned_start_hour_number=19 WHERE race_id=md5('reschedule-v2')::uuid;
SELECT private.assert_fixture((SELECT rider_submission_deadline_game_at='2000-07-24 17:30' AND metadata#>>'{registration_v2,stage1_start_game_at}'='2000-07-25T19:30:00' AND (metadata#>>'{registration_v2,reschedule_preserved_lock}')::boolean FROM public.race_entry_rules WHERE race_id=md5('reschedule-v2')::uuid),'post-lock postponement preserves original lock and updates actual start');
SELECT private.assert_fixture((SELECT status='accepted' FROM public.race_team_entries WHERE race_id=md5('reschedule-v2')::uuid AND club_id=md5('access-club4')::uuid),'rescheduling never changes accepted team status');
DO $t$ BEGIN
 BEGIN
  UPDATE public.race_stages SET planned_start_hour_number=18 WHERE race_id=md5('reschedule-v2')::uuid;
  SET CONSTRAINTS ALL IMMEDIATE;
  RAISE EXCEPTION 'fixture expected locked advance rejection';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%cannot advance an already locked race%' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: already locked race cannot be advanced silently';
END $t$;
UPDATE public.race_stages SET planned_start_hour_number=18 WHERE race_id=md5('reschedule-legacy')::uuid;
SELECT private.assert_fixture((SELECT metadata#>>'{registration_v2,version}' IS NULL AND applications_close_game_date='2000-07-13' FROM public.race_entry_rules WHERE race_id=md5('reschedule-legacy')::uuid),'unmarked race rescheduling remains unchanged');
SELECT private.assert_fixture((SELECT NOT (public.season_calendar_sanitize_metadata_v1(metadata||'{"retain_fixture":"yes"}',1,2,'entry_rule')?'registration_v2') AND public.season_calendar_sanitize_metadata_v1(metadata||'{"retain_fixture":"yes"}',1,2,'entry_rule')->>'retain_fixture'='yes' FROM public.race_entry_rules WHERE race_id=md5('reschedule-v2')::uuid),'actual season sanitizer drops previous registration marker but preserves unrelated metadata');
SELECT private.assert_fixture((SELECT metadata#>>'{registration_v2,version}'='2' FROM public.race_entry_rules WHERE race_id=md5('reschedule-v2')::uuid),'season copy does not mutate historical source');
UPDATE private.fixture_clock SET now_game='2000-01-15 12:00+00';
SELECT public.process_race_application_window_notifications_v1();
SELECT private.assert_fixture(EXISTS(SELECT 1 FROM public.notifications WHERE payload_json->>'registration_event_v2'='mixed_rule_change') AND NOT EXISTS(SELECT 1 FROM public.notifications WHERE payload_json->>'season_number'='1' AND payload_json->>'rule'='january_16_31_close_d3_february_onward_close_d7'),'mixed calendar does not send obsolete deadline claim');
UPDATE private.fixture_clock SET now_game='2001-01-15 12:00+00';
SELECT public.process_race_application_window_notifications_v1();
SELECT private.assert_fixture(EXISTS(SELECT 1 FROM public.notifications WHERE payload_json->>'season_number'='2' AND payload_json->>'rule'='january_16_31_close_d3_february_onward_close_d7'),'unmarked season retains original notification');
