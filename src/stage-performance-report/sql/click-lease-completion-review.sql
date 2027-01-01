-- Review candidate only; requires retention and lease candidates.
BEGIN;
CREATE FUNCTION public.finish_stage_report_job_v1(p_job_id uuid,p_token uuid,p_report jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF p_token IS NULL OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN jsonb_build_object('status','busy_or_invalid'); END IF;
 SELECT * INTO j FROM public.race_stage_team_report_jobs WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','stale'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF j.expires_game_at<=game_now THEN
 UPDATE public.race_stage_team_report_jobs SET status='failed',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 RETURN jsonb_build_object('status','expired');
 END IF;
 IF p_report IS NULL THEN
 UPDATE public.race_stage_team_report_jobs SET attempts=attempts+1,status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,next_attempt_at=clock_timestamp()+interval '5 minutes',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 RETURN jsonb_build_object('status',CASE WHEN j.attempts+1>=3 THEN 'failed' ELSE 'retry' END);
 END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN
 UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,next_attempt_at=clock_timestamp()+interval '5 minutes' WHERE id=j.id;
 RETURN jsonb_build_object('status','deferred');
 END IF;
 IF jsonb_typeof(p_report) IS DISTINCT FROM 'object' OR p_report->>'teamId' IS DISTINCT FROM j.team_id::text OR p_report->>'reportVersion' IS DISTINCT FROM j.report_version::text OR octet_length(p_report::text)>262144 THEN RAISE EXCEPTION 'invalid report payload'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=j.team_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 OR NOT EXISTS(SELECT 1 FROM public.race_operations_stage_status_v1 p WHERE p.stage_id=j.stage_id AND p.race_id=j.race_id AND p.calculation_run_id=j.simulation_run_id AND p.results_published IS TRUE AND p.completion_status='done' AND p.calculation_status='done' AND p.is_cancelled IS FALSE)
 OR NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=j.stage_id AND s.race_id=j.race_id AND s.team_id=j.team_id AND s.simulation_run_id=j.simulation_run_id)
 OR EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=j.stage_id AND s.race_id=j.race_id AND s.simulation_run_id IS DISTINCT FROM j.simulation_run_id)
 THEN RETURN jsonb_build_object('status','ineligible'); END IF;
 INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
 VALUES(j.race_id,j.stage_id,j.team_id,j.simulation_run_id,j.report_version,p_report,j.expires_game_at)
 ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
 UPDATE public.race_stage_team_report_jobs SET status='completed',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 RETURN jsonb_build_object('status','completed');
END $$;
REVOKE ALL ON FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) TO service_role;
COMMIT;

