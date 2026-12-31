-- Review candidate only. Caller must run after existing critical automation.
-- Returns dispatch intent; transport and scheduler wiring remain separate.
BEGIN;
CREATE FUNCTION ppm_global_background_private.stage_report_cycle_v1()
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp; candidate record; admitted integer;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0)) THEN RETURN 'busy'; END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN 'deferred'; END IF;
 IF NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() AND NOT block_critical) THEN RETURN 'deferred'; END IF;
 IF EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending') THEN RETURN 'deferred'; END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN 'deferred'; END IF;
 IF ppm_global_background_private.cleanup_stage_reports_daily_v1()>0 THEN RETURN 'cleaned'; END IF;
 SELECT l.stage_id,l.simulation_run_id INTO candidate
 FROM public.race_stage_report_publication_clock l
 JOIN public.race_operations_stage_status_v1 p ON p.stage_id=l.stage_id AND p.race_id=l.race_id AND p.calculation_run_id=l.simulation_run_id
 WHERE l.published_game_at>game_now-interval '10 days' AND l.published_game_at<=game_now
 AND p.results_published IS TRUE AND p.calculation_status='done' AND p.completion_status='done' AND p.is_cancelled IS FALSE
 AND EXISTS(SELECT 1 FROM public.race_stage_results s JOIN public.clubs c ON c.id=s.team_id JOIN auth.users u ON u.id=c.owner_user_id
 WHERE s.stage_id=l.stage_id AND s.race_id=l.race_id AND s.simulation_run_id=l.simulation_run_id
 AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs j WHERE j.stage_id=l.stage_id AND j.simulation_run_id=l.simulation_run_id AND j.team_id=s.team_id AND j.report_version=1))
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=l.stage_id AND s.race_id=l.race_id AND s.simulation_run_id IS DISTINCT FROM l.simulation_run_id)
 ORDER BY l.published_game_at,l.stage_id,l.simulation_run_id LIMIT 1;
 IF FOUND THEN
 admitted:=public.enqueue_stage_reports_from_publication_v1(candidate.stage_id,candidate.simulation_run_id);
 IF admitted>0 THEN RETURN 'admitted'; END IF;
 END IF;
 IF ppm_global_background_private.reserve_stage_report_dispatch_v1() THEN RETURN 'dispatch'; END IF;
 RETURN 'idle';
END $$;
CREATE INDEX stage_report_publication_game_clock_idx ON public.race_stage_report_publication_clock(published_game_at,stage_id,simulation_run_id);
REVOKE ALL ON FUNCTION ppm_global_background_private.stage_report_cycle_v1() FROM PUBLIC,anon,authenticated;
COMMIT;
