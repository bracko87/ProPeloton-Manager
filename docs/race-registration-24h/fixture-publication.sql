\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';
SELECT set_config('request.jwt.claim.role','service_role',false),set_config('fixture.uid','',false);
CREATE TABLE private.fixture_worker_output(payload jsonb);
\copy private.fixture_worker_output(payload) FROM '/tmp/registration-v2-worker-output.json' WITH (FORMAT csv, DELIMITER E'\x1f', QUOTE E'\x1e')
CREATE FUNCTION private.fixture_pub_stage() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT (payload#>>'{input,stage,stageId}')::uuid FROM private.fixture_worker_output $$;
CREATE FUNCTION private.fixture_pub_run() RETURNS uuid LANGUAGE sql IMMUTABLE AS $$ SELECT md5('registration-v2-official-run')::uuid $$;
CREATE FUNCTION private.fixture_pub_race() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT (payload#>>'{input,race,raceId}')::uuid FROM private.fixture_worker_output $$;
INSERT INTO public.race_stage_simulation_runs(id,race_id,stage_id,engine_version,simulation_mode,status,result_summary_json)
VALUES(private.fixture_pub_run(),private.fixture_pub_race(),private.fixture_pub_stage(),'race_engine_ts_v1','deterministic_road_race_v1','running','{"calculation_contract":"phase11b_claim_pending_v1"}');
INSERT INTO public.race_stage_automation_state(stage_id,simulation_run_id,last_status) VALUES(private.fixture_pub_stage(),private.fixture_pub_run(),'claimed');
-- Fixture data is accessed by the owner; actual worker RPCs run under service role.
SELECT private.fixture_pub_stage() AS fixture_stage,private.fixture_pub_run() AS fixture_run,payload->'input' AS fixture_input,payload->'output' AS fixture_output FROM private.fixture_worker_output \gset
SET ROLE service_role;
SELECT public.universal_race_stage_submit_calculation_v1(:'fixture_stage'::uuid,:'fixture_run'::uuid,:'fixture_input'::jsonb,:'fixture_output'::jsonb) AS fixture_hidden \gset
SELECT public.universal_race_stage_submit_calculation_v1(:'fixture_stage'::uuid,:'fixture_run'::uuid,:'fixture_input'::jsonb,:'fixture_output'::jsonb) AS fixture_retry \gset
RESET ROLE;
SELECT private.assert_fixture((:'fixture_hidden'::jsonb->>'status')='calculated_hidden' AND (:'fixture_hidden'::jsonb->>'official_outputs_persisted')='false','actual worker stores hidden calculation, not official results');
SELECT private.assert_fixture((:'fixture_retry'::jsonb->>'idempotent_duplicate_submit')='true','identical hidden submission is idempotent');
SELECT private.assert_fixture(NOT EXISTS(SELECT 1 FROM public.race_stage_results) AND NOT EXISTS(SELECT 1 FROM public.race_stage_authoritative_runs),'hidden output leaves result and authority tables empty');
DO $test$
BEGIN
 BEGIN
  PERFORM public.universal_race_stage_submit_calculation_v1(private.fixture_pub_stage(),private.fixture_pub_run(),payload->'input',(payload->'output')||'{"fixture_conflict":true}'::jsonb) FROM private.fixture_worker_output;
  RAISE EXCEPTION 'fixture expected conflict';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%different calculated hidden output%' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: different duplicate calculation rejected';
END $test$;
UPDATE public.race_stage_automation_state SET last_status='replay_live',details=jsonb_build_object('replay_closes_at_real',clock_timestamp()-interval '1 second') WHERE stage_id=private.fixture_pub_stage();
UPDATE private.fixture_clock SET now_game='2000-04-20 14:59+00';
SELECT private.assert_fixture((public.universal_race_stage_finalize_v1(private.fixture_pub_stage())->>'status')='deferred_not_before_reveal','official result deferred before stage start plus 30 minutes');
UPDATE private.fixture_clock SET now_game='2000-04-20 15:00+00';
UPDATE public.race_stage_automation_state SET details=jsonb_build_object('replay_closes_at_real',clock_timestamp()+interval '1 hour');
DO $test$ BEGIN
 BEGIN PERFORM public.universal_race_stage_finalize_v1(private.fixture_pub_stage()); RAISE EXCEPTION 'fixture expected replay guard';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%replay window has not closed%' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: official result also requires replay close';
END $test$;
UPDATE public.race_stage_automation_state SET details=jsonb_build_object('replay_closes_at_real',clock_timestamp()-interval '1 second');
INSERT INTO public.race_stage_report_events(race_id,stage_id,event_order,event_type,title,metadata) VALUES(private.fixture_pub_race(),private.fixture_pub_stage(),1,'summary','Synthetic route setup','{}');
INSERT INTO public.race_stage_results(race_id,stage_id,rider_id,team_id,status,output_contract) SELECT race_id,private.fixture_pub_stage(),rider_id,team_id,'finished','pre_run_legacy_results_v1' FROM public.race_participant_riders WHERE race_id=private.fixture_pub_race() LIMIT 1;
DO $test$ BEGIN
 BEGIN PERFORM public.universal_race_stage_finalize_v1(private.fixture_pub_stage()); RAISE EXCEPTION 'fixture expected official conflict';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM NOT LIKE '%already has official output/authority%' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: existing official output protected against overwrite';
END $test$;
SELECT private.assert_fixture((SELECT count(*)=1 FROM public.race_stage_results) AND (SELECT count(*)=1 FROM public.race_stage_report_events WHERE title='Synthetic route setup'),'conflict rolls back setup report deletion too');
DELETE FROM public.race_stage_results WHERE output_contract='pre_run_legacy_results_v1';
SELECT set_config('fixture.fail_classification','yes',false);
DO $test$ BEGIN
 BEGIN PERFORM public.universal_race_stage_finalize_v1(private.fixture_pub_stage()); RAISE EXCEPTION 'fixture expected downstream failure';
 EXCEPTION WHEN OTHERS THEN IF SQLERRM <> 'fixture downstream failure' THEN RAISE; END IF; END;
 RAISE NOTICE 'PASS: injected downstream failure aborts actual publication transaction';
END $test$;
SELECT private.assert_fixture(NOT EXISTS(SELECT 1 FROM public.race_stage_results) AND NOT EXISTS(SELECT 1 FROM public.race_stage_rider_states) AND NOT EXISTS(SELECT 1 FROM public.race_stage_authoritative_runs) AND NOT EXISTS(SELECT 1 FROM private.fixture_publication_effects),'failed publication rolls back official rows, rider state, authority and downstream writes');
SELECT private.assert_fixture((SELECT status='running' FROM public.race_stage_simulation_runs WHERE id=private.fixture_pub_run()) AND (SELECT last_status='replay_live' FROM public.race_stage_automation_state WHERE stage_id=private.fixture_pub_stage()),'failed publication preserves retriable hidden calculation');
SELECT set_config('fixture.fail_classification','no',false);
SET ROLE service_role;
SELECT public.universal_race_stage_finalize_v1(:'fixture_stage'::uuid) AS fixture_published \gset
SELECT public.universal_race_stage_finalize_v1(:'fixture_stage'::uuid) AS fixture_published_retry \gset
RESET ROLE;
SELECT private.assert_fixture((:'fixture_published'::jsonb->>'status')='published' AND (:'fixture_published'::jsonb->>'stage_result_count')::int=10,'actual official writer publishes all ten riders');
SELECT private.assert_fixture((SELECT count(*)=10 FROM public.race_stage_results WHERE simulation_run_id=private.fixture_pub_run() AND output_contract='run_scoped_v1'),'ten run-scoped result rows persisted');
SELECT private.assert_fixture(NOT EXISTS((SELECT rider_id,team_id FROM public.race_stage_results WHERE simulation_run_id=private.fixture_pub_run()) EXCEPT (SELECT rider_id,team_id FROM public.race_participant_riders WHERE race_id=private.fixture_pub_race())) AND (SELECT count(*)=10 FROM public.race_participant_riders WHERE race_id=private.fixture_pub_race()),'official roster matches finalized participants including developing squad');
SELECT private.assert_fixture((SELECT count(*)=10 FROM public.race_stage_rider_states WHERE simulation_run_id=private.fixture_pub_run()) AND (SELECT count(*)=1 FROM public.race_stage_authoritative_runs WHERE simulation_run_id=private.fixture_pub_run()),'ten rider state rows and one official authority persisted');
SELECT private.assert_fixture((SELECT count(*)>0 AND bool_and(metadata->>'simulation_run_id'=private.fixture_pub_run()::text) FROM public.race_stage_report_events),'calculated report rows replace only setup report');
SELECT private.assert_fixture((SELECT count(*)=9 FROM private.fixture_publication_effects),'all nine downstream effect handoffs executed exactly once (instrumented stubs)');
SELECT private.assert_fixture((:'fixture_published_retry'::jsonb->>'status')='already_published' AND (SELECT count(*)=10 FROM public.race_stage_results),'publication retry does not duplicate official results or side-effect handoffs');
SELECT private.assert_fixture((SELECT status='completed' FROM public.races WHERE id=private.fixture_pub_race()) AND (SELECT applications_status='race_finished' AND metadata#>>'{registration_v2,version}'='2' FROM public.race_entry_rules WHERE race_id=private.fixture_pub_race()),'completed race closes registration while retaining version marker');
SELECT private.assert_fixture((SELECT status='completed' FROM public.race_stage_simulation_runs WHERE id=private.fixture_pub_run()) AND (SELECT last_status='published' AND (details->>'official_outputs_persisted')::boolean FROM public.race_stage_automation_state WHERE stage_id=private.fixture_pub_stage()),'run and lifecycle both report official publication');
