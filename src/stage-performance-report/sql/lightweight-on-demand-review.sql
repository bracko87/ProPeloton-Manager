-- PRIVATE LECO REVIEW ONLY. No migration, automatic schedule, race-engine or source writes.
BEGIN;
SET LOCAL lock_timeout='100ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id<>'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 THEN RAISE EXCEPTION 'LECO-only pilot required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='report_job_single_lease_idx')
 OR NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='race_stage_results_simulation_run_idx')
 OR NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='race_stage_rider_states_simulation_run_id_rider_id_key')
 OR NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='idx_race_stage_incidents_run')
 THEN RAISE EXCEPTION 'required bounded lookup indexes missing'; END IF;
END $guard$;
-- A conservative admission proxy, not a CPU/RAM measurement. No scheduler state is changed.
CREATE FUNCTION private.stage_report_lightweight_capacity_v1() RETURNS boolean
LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $fn$
 SELECT count(*) FILTER(WHERE backend_type='client backend' AND pid<>pg_backend_pid() AND state='active')<4
 AND count(*) FILTER(WHERE backend_type='client backend')<floor(current_setting('max_connections')::numeric*0.8)
 FROM pg_stat_activity
$fn$;
REVOKE ALL ON FUNCTION private.stage_report_lightweight_capacity_v1() FROM PUBLIC,anon,authenticated,service_role;

-- Atomic, bounded, team-scoped read + one cache insert. It never reads result_summary_json,
-- replay frames, phase checkpoints or race plans. Use the existing report-only lock, NOT
-- the global simulation/scheduler lane. Active legacy leases also prevent this path.
CREATE FUNCTION public.generate_lightweight_stage_report_v1(p_stage_id uuid,p_team_id uuid,p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET lock_timeout='100ms' AS $fn$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
 rr jsonb; rec jsonb; cmds jsonb; inc jsonb; result jsonb;
 rider_count integer; recovery_count integer; incident_count integer; engine text;
BEGIN
 IF p_team_id IS DISTINCT FROM 'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid
 OR p_user_id IS NULL
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id)
 OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=p_team_id AND c.owner_user_id=p_user_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 THEN RETURN jsonb_build_object('status','busy'); END IF;
 IF NOT private.stage_report_lightweight_capacity_v1() THEN RETURN jsonb_build_object('status','deferred'); END IF;
 -- Never steal a live lease. Expired legacy leases are recovered at most one at a time,
 -- with no report generated in that transaction and with the normal retry policy.
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL AND lease_until>clock_timestamp()) THEN RETURN jsonb_build_object('status','busy'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL) THEN
  UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,attempts=least(attempts+1,3),status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,next_attempt_at=clock_timestamp()+interval '5 minutes' WHERE lease_token IS NOT NULL AND lease_until<=clock_timestamp();
  UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
  RETURN jsonb_build_object('status','deferred');
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_click_gate_v1 WHERE singleton AND next_at<=clock_timestamp()) THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 SELECT x.* INTO j FROM public.race_stage_team_report_jobs x
 JOIN public.race_stage_automation_state s ON s.stage_id=x.stage_id AND s.race_id=x.race_id AND s.simulation_run_id=x.simulation_run_id
 JOIN public.race_stages st ON st.id=x.stage_id AND st.race_id=x.race_id AND st.weather_cancelled IS FALSE
 LEFT JOIN public.race_operations_stage_status_v1 p ON p.stage_id=x.stage_id
 JOIN public.race_stage_authoritative_runs a ON a.stage_id=x.stage_id AND a.race_id=x.race_id AND a.simulation_run_id=x.simulation_run_id
 WHERE x.stage_id=p_stage_id AND x.team_id=p_team_id AND x.report_version=1 AND x.status='pending' AND x.attempts<3
 AND x.next_attempt_at<=clock_timestamp() AND x.expires_game_at>game_now
 AND s.last_status='published' AND s.last_published_at IS NOT NULL
 AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb
 AND (p.stage_id IS NULL OR (p.race_id=x.race_id AND p.calculation_run_id=x.simulation_run_id AND p.results_published IS TRUE AND p.results_published_at_real IS NOT NULL AND p.calculation_status='done' AND p.completion_status='done' AND p.is_cancelled IS FALSE))
 LIMIT 1 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','idle'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_team_reports r WHERE r.stage_id=j.stage_id AND r.team_id=j.team_id AND r.simulation_run_id=j.simulation_run_id AND r.report_version=1) THEN
  UPDATE public.race_stage_team_report_jobs SET status='completed' WHERE id=j.id;
  RETURN jsonb_build_object('status','completed');
 END IF;
 SELECT r.engine_version INTO engine FROM public.race_stage_simulation_runs r WHERE r.id=j.simulation_run_id AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.status='completed';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF (SELECT count(*) FROM (SELECT 1 FROM public.race_stage_results r WHERE r.stage_id=j.stage_id LIMIT 513) bounded)>512 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_results r WHERE r.stage_id=j.stage_id AND r.race_id=j.race_id AND r.simulation_run_id IS DISTINCT FROM j.simulation_run_id) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 -- The 17th rider / 65th incident means an oversized source, never silently truncated.
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.rank NULLS LAST,x.rider_id),'[]'::jsonb),count(*) INTO rr,rider_count
 FROM (SELECT r.rider_id,r.rider_name_snapshot,r.rank,r.status,r.elapsed_seconds,r.gap_seconds,r.finish_points,r.sprint_points,r.mountain_points
 FROM public.race_stage_results r WHERE r.simulation_run_id=j.simulation_run_id AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.team_id=j.team_id LIMIT 17) x;
 IF rider_count<1 OR rider_count>16 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('riderId',s.rider_id,'startEnergy',s.start_stamina,'finishEnergy',s.finish_stamina,'fatigueBefore',s.fatigue_before_stage,'fatigueAfterStage',s.fatigue_after_stage,'appliedFatigueGain',s.fatigue_gain) ORDER BY s.rider_id),'[]'::jsonb),
 coalesce(jsonb_agg(jsonb_build_object('riderId',s.rider_id,'stageRole',s.role_code,'phases','[]'::jsonb) ORDER BY s.rider_id),'[]'::jsonb),count(*)
 INTO rec,cmds,recovery_count
 FROM jsonb_array_elements(rr) x
 CROSS JOIN LATERAL (SELECT r.rider_id,r.start_stamina,r.finish_stamina,r.fatigue_before_stage,r.fatigue_after_stage,r.fatigue_gain,r.role_code FROM public.race_stage_rider_states r WHERE r.simulation_run_id=j.simulation_run_id AND r.rider_id=(x->>'rider_id')::uuid AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.team_id=j.team_id AND r.start_stamina IS NOT NULL AND r.finish_stamina IS NOT NULL LIMIT 1) s;
 -- Do not produce or charge for a result-only report if the recovery evidence is absent.
 IF recovery_count=0 OR recovery_count>rider_count THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.km_marker NULLS LAST,x.rider_id),'[]'::jsonb),count(*) INTO inc,incident_count
 FROM (SELECT i.rider_id,i.incident_type,i.incident_severity,i.km_marker,i.phase_number,i.terrain_type,i.time_loss_seconds,i.caused_dnf
 FROM public.race_stage_incidents i WHERE i.simulation_run_id=j.simulation_run_id AND i.race_id=j.race_id AND i.stage_id=j.stage_id AND i.team_id=j.team_id AND EXISTS(SELECT 1 FROM jsonb_array_elements(rr) r WHERE r->>'rider_id'=i.rider_id::text) LIMIT 65) x;
 IF incident_count>64 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 result:=jsonb_build_object('reportVersion',1,'teamId',j.team_id,'evidenceSource','official_stage_rows_v1','engine',jsonb_build_object('engineVersion',engine),
 'coverage',jsonb_build_object('participants',rider_count,'recovery',recovery_count,'commands',0,'resources',0),
 'results',rr,'recovery',rec,'commands',cmds,'incidents',inc,'incidentEvidenceAvailable',true,
 'tactics','[]'::jsonb,'energy','[]'::jsonb,'objectives','[]'::jsonb,'resources','[]'::jsonb,'suitability','[]'::jsonb,'recommendations','[]'::jsonb);
 IF octet_length(result::text)>65536 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 -- Recheck pressure, exact official scope, expiry before a tiny cache write.
 IF NOT private.stage_report_lightweight_capacity_v1() OR public._get_current_game_clock_ts() IS NULL OR public._get_current_game_clock_ts()>=j.expires_game_at THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stages st WHERE st.id=j.stage_id AND st.race_id=j.race_id AND st.weather_cancelled IS FALSE) OR NOT EXISTS(SELECT 1 FROM public.race_stage_automation_state s JOIN public.race_stage_authoritative_runs a ON a.stage_id=s.stage_id AND a.simulation_run_id=s.simulation_run_id WHERE s.stage_id=j.stage_id AND s.simulation_run_id=j.simulation_run_id AND s.race_id=j.race_id AND a.race_id=j.race_id AND s.last_status='published' AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
 VALUES(j.race_id,j.stage_id,j.team_id,j.simulation_run_id,1,result,j.expires_game_at) ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
 UPDATE public.race_stage_team_report_jobs SET status='completed' WHERE id=j.id;
 UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
 IF NOT FOUND THEN RAISE EXCEPTION 'report cooldown gate missing'; END IF;
 RETURN jsonb_build_object('status','completed');
EXCEPTION WHEN lock_not_available THEN RETURN jsonb_build_object('status','deferred');
END $fn$;
REVOKE ALL ON FUNCTION public.generate_lightweight_stage_report_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.generate_lightweight_stage_report_v1(uuid,uuid,uuid) TO service_role;
COMMIT;
