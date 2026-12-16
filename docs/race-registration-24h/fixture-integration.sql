-- Execute only on the synthetic, disposable PostgreSQL fixture.
\set ON_ERROR_STOP on
SET TIME ZONE 'Pacific/Honolulu'; -- deliberately not UTC
CREATE FUNCTION private.assert_fixture(p_ok boolean,p_label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF p_ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAILED: %',p_label; END IF; RAISE NOTICE 'PASS: %',p_label; END $$;

INSERT INTO public.races(id,name,category,start_date,end_date) VALUES
 ('00000000-0000-0000-0000-000000000001','Fixture ordinary race','2.1','2000-02-20','2000-02-20'),
 ('00000000-0000-0000-0000-000000000002','Fixture early January','1.2','2000-01-15','2000-01-15'),
 ('00000000-0000-0000-0000-000000000003','Fixture WorldTour','2.UWT','2000-02-20','2000-02-20'),
 ('00000000-0000-0000-0000-000000000004','Fixture historical protected','1.2','2000-01-05','2000-01-05');
INSERT INTO public.race_entry_rules(race_id,applications_open_game_date,applications_close_game_date,applications_status)
 SELECT id,CASE WHEN start_date<'2000-02-01' THEN date '2000-01-01' ELSE date '2000-01-10' END,start_date-1,'not_open' FROM public.races;
UPDATE public.race_entry_rules SET applications_status='closed' WHERE race_id='00000000-0000-0000-0000-000000000004';
INSERT INTO public.race_stages(race_id,stage_date,planned_start_hour_number,planned_start_minute)
 SELECT id,start_date,14,30 FROM public.races;
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000001')->>'enabled')::boolean,'ordinary race opted in');
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000002')->>'enabled')::boolean,'early January opted in');
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000003')->>'enabled')::boolean,'WorldTour opted in');
SELECT private.assert_fixture(NOT (private.registration_v2_enable_race('00000000-0000-0000-0000-000000000004')->>'enabled')::boolean,'closed race protected');
SELECT private.assert_fixture((SELECT applications_open_game_date='2000-01-21' AND applications_close_game_date='2000-02-06' AND rider_submission_deadline_game_at=timestamp '2000-02-19 14:30' AND metadata #>> '{registration_v2,preliminary_game_at}'='2000-01-30T00:00:00' FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000001'),'30/21/14/1 calendar and stage-specific lock');
SELECT private.assert_fixture((SELECT applications_close_game_date='2000-01-14' AND rider_submission_deadline_game_at=timestamp '2000-01-15 11:30' FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000002'),'January 15 three-hour exception');
UPDATE public.race_entry_rules SET metadata='{}',applications_close_game_date='2000-02-19' WHERE race_id='00000000-0000-0000-0000-000000000001';
SELECT private.assert_fixture((SELECT applications_close_game_date='2000-02-06' AND metadata #>> '{registration_v2,version}'='2' FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000001'),'legacy recalculation cannot erase policy');
INSERT INTO public.clubs(id,owner_user_id,name,club_tier,country_code)
 SELECT md5('club'||n)::uuid,md5('user'||n)::uuid,'Fixture club '||n,CASE WHEN n<=16 THEN 'worldteam' ELSE 'proteam' END,'DE' FROM generate_series(1,21) n;
UPDATE private.fixture_clock SET now_game='2000-01-29 23:59+00';
INSERT INTO public.race_team_entries(race_id,club_id,acceptance_score) SELECT '00000000-0000-0000-0000-000000000001',md5('club'||n)::uuid,100-n FROM generate_series(1,20) n;
SELECT private.assert_fixture((SELECT count(*)=20 FROM public.notifications WHERE payload_json->>'registration_event_v2'='application_received'),'application notification per entry');
SELECT private.assert_fixture(private.registration_v2_review_one('00000000-0000-0000-0000-000000000001')=0,'no early shortlist');
UPDATE private.fixture_clock SET now_game='2000-01-30 00:00+00';
SELECT private.assert_fixture(private.registration_v2_review_one('00000000-0000-0000-0000-000000000001')=20,'shortlist processes 20 applications');
SELECT private.assert_fixture((SELECT count(*) FILTER(WHERE status='under_review')=13 AND count(*) FILTER(WHERE status='declined')=7 FROM public.race_team_entries WHERE race_id='00000000-0000-0000-0000-000000000001'),'12 slots / 20 applicants -> 13 retained, seven declined');
SELECT private.assert_fixture((SELECT count(*)=13 FROM public.notifications WHERE payload_json->>'registration_event_v2'='preliminary_retained'),'shortlist notification');
SELECT private.assert_fixture((SELECT count(*)=7 FROM public.notifications WHERE payload_json->>'registration_event_v2'='preliminary_rejected'),'preliminary rejection notification');
SELECT private.assert_fixture(private.registration_v2_review_one('00000000-0000-0000-0000-000000000001')=0,'shortlist retry idempotent');
INSERT INTO public.race_team_entries(race_id,club_id,acceptance_score) VALUES('00000000-0000-0000-0000-000000000001',md5('club21')::uuid,150);
SELECT private.registration_v2_review_one('00000000-0000-0000-0000-000000000001');
SELECT private.assert_fixture((SELECT count(*) FILTER(WHERE status='under_review')=13 AND count(*) FILTER(WHERE status='declined')=8 FROM public.race_team_entries WHERE race_id='00000000-0000-0000-0000-000000000001'),'late application respects capacity');
SELECT private.assert_fixture((SELECT status='under_review' FROM public.race_team_entries WHERE race_id='00000000-0000-0000-0000-000000000001' AND club_id=md5('club21')::uuid),'strong late applicant shortlisted');
SELECT private.assert_fixture(NOT (public.review_race_applications_v1('00000000-0000-0000-0000-000000000001',true)->>'success')::boolean,'forced final selection blocked before deadline');
INSERT INTO public.race_team_entries(race_id,club_id,acceptance_score) SELECT '00000000-0000-0000-0000-000000000003',md5('club'||n)::uuid,100-n FROM generate_series(1,20) n;
SELECT private.registration_v2_review_one('00000000-0000-0000-0000-000000000003');
SELECT private.assert_fixture((SELECT count(*) FILTER(WHERE e.status='under_review' AND c.club_tier='worldteam')=11 AND count(*) FILTER(WHERE e.status='under_review' AND c.club_tier='proteam')=2 FROM public.race_team_entries e JOIN public.clubs c ON c.id=e.club_id WHERE e.race_id='00000000-0000-0000-0000-000000000003'),'WorldTour shortlist preserves quota and total cap');
UPDATE private.fixture_clock SET now_game='2000-02-06 00:00+00';
SELECT private.assert_fixture((public.review_race_applications_v1('00000000-0000-0000-0000-000000000001',false)->>'success')::boolean,'ordinary final review at exact cutoff');
SELECT private.assert_fixture((SELECT count(*) FILTER(WHERE status='accepted')=12 AND count(*) FILTER(WHERE status='declined')=9 FROM public.race_team_entries WHERE race_id='00000000-0000-0000-0000-000000000001'),'12 accepted and nine declined including late applicant');
SELECT private.assert_fixture((SELECT count(*)=12 FROM public.notifications WHERE payload_json->>'registration_event_v2'='final_accepted' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000001' AND action_url LIKE '/dashboard/race-preparation?%'),'acceptance notification opens preparation');
SELECT private.assert_fixture((SELECT count(*)=1 FROM public.notifications WHERE payload_json->>'registration_event_v2'='final_rejected' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000001'),'final rejection notices');
SELECT private.assert_fixture((public.review_race_applications_v1('00000000-0000-0000-0000-000000000003',false)->>'success')::boolean,'WorldTour final review');
SELECT private.assert_fixture((SELECT count(*) FILTER(WHERE e.status='accepted' AND c.club_tier='worldteam')=10 AND count(*) FILTER(WHERE e.status='accepted' AND c.club_tier='proteam')=2 FROM public.race_team_entries e JOIN public.clubs c ON c.id=e.club_id WHERE e.race_id='00000000-0000-0000-0000-000000000003'),'WorldTour final field 10+2');
UPDATE private.fixture_clock SET now_game='2000-02-17 14:30+00';
SELECT private.registration_v2_due_notices();
SELECT private.assert_fixture((SELECT count(*)=12 FROM public.notifications WHERE payload_json->>'registration_event_v2'='lock_reminder' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000001'),'72-hour-window reminder delivered');
UPDATE public.user_notifications SET deleted_at=now() WHERE notification_id IN (SELECT id FROM public.notifications WHERE payload_json->>'registration_event_v2'='lock_reminder');
SELECT private.registration_v2_due_notices();
SELECT private.assert_fixture((SELECT count(*)=12 FROM public.notifications WHERE payload_json->>'registration_event_v2'='lock_reminder' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000001'),'deleted notification not recreated on retry');
UPDATE private.fixture_clock SET now_game='2000-02-20 14:30+00';
UPDATE public.races SET status='active' WHERE id='00000000-0000-0000-0000-000000000001';
SELECT private.registration_v2_due_notices();
SELECT private.assert_fixture((SELECT count(*)=12 FROM public.notifications WHERE payload_json->>'registration_event_v2'='race_start' AND payload_json->>'race_id'='00000000-0000-0000-0000-000000000001'),'race-start trigger and scheduler deduplicate');
SELECT private.assert_fixture(NOT has_function_privilege('authenticated','private.registration_v2_enable_race(uuid)','execute') AND NOT has_function_privilege('anon','private.registration_v2_review_one(uuid)','execute'),'private policy writers not browser-executable');
SELECT private.assert_fixture(NOT private.registration_v2_quote_closed(timestamp '2000-02-20 00:01',timestamp '2000-02-19 14:30',timestamp '2000-02-20 14:30',true),'scheduler quote succeeds after midnight');
SELECT private.assert_fixture(private.registration_v2_quote_closed(timestamp '2000-02-20 00:01',timestamp '2000-02-19 14:30',timestamp '2000-02-20 14:30',false),'manager remains locked after midnight');

-- Historical empty-race completion flags must not silently disable the new D-21 review.
UPDATE private.fixture_clock SET now_game='2000-01-11 06:50+00';
INSERT INTO public.races(id,name,category,start_date,end_date,metadata) VALUES
 ('00000000-0000-0000-0000-000000000005','Stale empty legacy review','2.1','2000-04-20','2000-04-20','{"application_preselection_completed":true}'),
 ('00000000-0000-0000-0000-000000000006','Stale review with pending applicants','2.1','2000-04-20','2000-04-20','{"application_preselection_completed":true}'),
 ('00000000-0000-0000-0000-000000000007','Legacy review with a real decision','2.1','2000-04-20','2000-04-20','{"application_preselection_completed":true}');
INSERT INTO public.race_entry_rules(race_id,applications_open_game_date,applications_close_game_date,applications_status)
 SELECT id,'2000-02-20','2000-04-13','not_open' FROM public.races WHERE id IN ('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000006','00000000-0000-0000-0000-000000000007');
INSERT INTO public.race_team_entries(race_id,club_id,acceptance_score,status,review_round) VALUES
 ('00000000-0000-0000-0000-000000000006',md5('club1')::uuid,99,'under_review',0),
 ('00000000-0000-0000-0000-000000000007',md5('club1')::uuid,99,'provisionally_accepted',1);
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000005')->>'enabled')::boolean,'stale empty flag race opted in');
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000006')->>'enabled')::boolean,'stale pending flag race opted in');
SELECT private.assert_fixture((private.registration_v2_enable_race('00000000-0000-0000-0000-000000000007')->>'enabled')::boolean,'real legacy decision race opted in');
SELECT private.assert_fixture((SELECT metadata #>> '{registration_v2,preliminary_game_at}'='2000-03-30T00:00:00' FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000005'),'empty legacy flag cannot suppress D-21');
SELECT private.assert_fixture((SELECT metadata #>> '{registration_v2,preliminary_game_at}'='2000-03-30T00:00:00' FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000006'),'pending-only legacy flag cannot suppress D-21');
SELECT private.assert_fixture((SELECT metadata #>> '{registration_v2,preliminary_game_at}' IS NULL FROM public.race_entry_rules WHERE race_id='00000000-0000-0000-0000-000000000007'),'real prior review protected from retrospective shortlist');
SELECT private.assert_fixture((SELECT status='provisionally_accepted' FROM public.race_team_entries WHERE race_id='00000000-0000-0000-0000-000000000007'),'existing provisional selection unchanged');
