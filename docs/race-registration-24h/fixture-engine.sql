-- Actual engine SQL readers and readiness gates, using the completed scheduler fixture.
\set ON_ERROR_STOP on
SET TIME ZONE 'Pacific/Honolulu';
UPDATE private.fixture_clock SET now_game='2000-04-19 14:29+00';
UPDATE public.race_entry_rules SET min_teams=5 WHERE race_id='00000000-0000-0000-0000-000000000008';
UPDATE public.races SET metadata=metadata||'{"team_list_announcement_finalized":true}'::jsonb WHERE id='00000000-0000-0000-0000-000000000008';
SELECT private.assert_fixture((public.race_startlist_engine_readiness_v1('00000000-0000-0000-0000-000000000008')->>'reason')='rider_deadline_not_reached','engine cannot begin before exact lock');
UPDATE private.fixture_clock SET now_game='2000-04-20 11:30+00';
SELECT private.assert_fixture((public.race_startlist_engine_readiness_v1('00000000-0000-0000-0000-000000000008')->>'ready')::boolean,'five finalized teams satisfy actual readiness');
-- Even when stale participant snapshots exist, a pending human plan must block engine repair.
UPDATE public.race_preparations SET status='draft',startlist_status='draft' WHERE id=md5('schedprep5')::uuid;
SELECT private.assert_fixture((public.race_startlist_engine_readiness_v1('00000000-0000-0000-0000-000000000008')->>'reason')='registration_v2_human_preparation_pending','pending human draft blocks otherwise complete engine field');
SELECT private.assert_fixture((public.race_startlist_engine_self_heal_v1('00000000-0000-0000-0000-000000000008')->>'reason')='registration_v2_human_preparation_pending','ordinary engine repair cannot replace pending human draft');
SELECT private.assert_fixture((public.repair_race_startlist_consistency_v1('00000000-0000-0000-0000-000000000008')->>'reason')='registration_v2_human_preparation_pending','consistency repair cannot bypass pending human draft');
SELECT private.assert_fixture((public.finalize_race_startlist_captains_v1('00000000-0000-0000-0000-000000000008')->>'reason')='registration_v2_human_preparation_pending','captain repair cannot bypass pending human draft');
UPDATE public.race_preparations SET status='submitted',startlist_status='submitted' WHERE id=md5('schedprep5')::uuid;
-- A developing squad shares the owner's preparation but has a different sporting ID.
INSERT INTO public.clubs(id,owner_user_id,name,club_tier,country_code,club_type,parent_club_id)
 VALUES(md5('sched-developing')::uuid,md5('scheduser1')::uuid,'Fixture developing squad','worldteam','DE','developing',md5('schedclub1')::uuid);
INSERT INTO public.club_riders SELECT md5('sched-developing')::uuid,rider_id FROM public.club_riders WHERE club_id=md5('schedclub1')::uuid;
UPDATE public.race_preparations SET participating_club_id=md5('sched-developing')::uuid,engine_payload_json='{}' WHERE id=md5('schedprep1')::uuid;
SELECT public.sync_submitted_race_preparation_to_participants_v1(md5('schedprep1')::uuid);
SELECT private.assert_fixture((public.race_startlist_engine_readiness_v1('00000000-0000-0000-0000-000000000008')->>'ready')::boolean,'developing squad ready under its sporting identity');
SELECT private.assert_fixture((SELECT count(*)=10 AND count(preparation_id)=10 AND count(stage_plan_id)=10 FROM public.race_engine_get_stage_rider_inputs_v1((SELECT id FROM public.race_stages WHERE race_id='00000000-0000-0000-0000-000000000008'))),'engine reader receives exactly ten riders with their plans');
SELECT private.assert_fixture((SELECT count(*)=2 AND count(*) FILTER(WHERE preparation_id=md5('schedprep1')::uuid)=2 FROM public.race_engine_get_stage_rider_inputs_v1((SELECT id FROM public.race_stages WHERE race_id='00000000-0000-0000-0000-000000000008')) WHERE team_id=md5('sched-developing')::uuid),'developing squad rider inputs find owner preparation without legacy payload');
-- Export only fixture rows to the same ephemeral runner for the pure TypeScript engine.
\pset tuples_only on
\pset format unaligned
\o /tmp/registration-v2-engine-input.json
SELECT jsonb_build_object(
 'race',jsonb_build_object('id',r.id,'race_type','one_day','stage_count',1),
 'stage',jsonb_build_object('id',s.id,'race_id',r.id,'stage_number',1,'stage_format','road_race','terrain_type','flat','profile_type','sprinter','finish_type','flat_finish','distance_km',120,'elevation_gain_m',500),
 'profile',jsonb_build_object('distance_km',120,'terrain_type','flat','profile_type','sprinter','elevation_gain_m',500,'profile_points',jsonb_build_array(jsonb_build_object('km',0,'elevation_m',10),jsonb_build_object('km',60,'elevation_m',120),jsonb_build_object('km',120,'elevation_m',15))),
 'stagePoints',jsonb_build_array(jsonb_build_object('id',md5('fixture-start')::uuid,'point_type','START','km_from_start',0,'name','Start','points_scheme','[]'::jsonb,'time_bonus_seconds','[]'::jsonb,'sort_order',0),jsonb_build_object('id',md5('fixture-finish')::uuid,'point_type','FINISH','km_from_start',120,'name','Finish','points_scheme','[10,6,4]'::jsonb,'time_bonus_seconds','[]'::jsonb,'sort_order',1,'is_finish_point',true)),
 'participantTeams',(SELECT jsonb_agg(to_jsonb(t) ORDER BY t.team_id) FROM public.race_participant_teams t WHERE t.race_id=r.id),
 'participantRiders',(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.team_id,p.rider_id) FROM public.race_participant_riders p WHERE p.race_id=r.id),
 'riderInputRows',(SELECT jsonb_agg(to_jsonb(i) ORDER BY i.team_id,i.rider_id) FROM public.race_engine_get_stage_rider_inputs_v1(s.id) i),
 'phaseCommandRows','[]'::jsonb,
 'lockedPlanRows',(SELECT jsonb_agg(jsonb_build_object('id',sp.id,'team_id',p.participating_club_id,'club_id',p.participating_club_id,'status','locked','team_tactic_json',jsonb_build_object('plan','balanced')) ORDER BY p.participating_club_id) FROM public.race_preparations p JOIN public.race_stage_plans sp ON sp.race_preparation_id=p.id WHERE p.race_id=r.id AND p.status='submitted'),
 'deterministicSeed','registration-v2-disposable-stage-1'
) FROM public.races r JOIN public.race_stages s ON s.race_id=r.id WHERE r.id='00000000-0000-0000-0000-000000000008';
\o
