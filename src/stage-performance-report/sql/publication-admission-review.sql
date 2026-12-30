-- Review candidate only. Run outside official publication transaction.
BEGIN;
CREATE FUNCTION public.enqueue_stage_reports_from_publication_v1(p_stage_id uuid,p_run_id uuid)
RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp; n integer;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN 0; END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN 0; END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN 0; END IF;
 INSERT INTO public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at)
 SELECT DISTINCT l.race_id,l.stage_id,s.team_id,l.simulation_run_id,1,l.published_game_at+interval '10 days'
 FROM public.race_stage_report_publication_clock l
 JOIN public.race_operations_stage_status_v1 p ON p.stage_id=l.stage_id AND p.race_id=l.race_id AND p.calculation_run_id=l.simulation_run_id
 JOIN public.race_stage_results s ON s.stage_id=l.stage_id AND s.race_id=l.race_id AND s.simulation_run_id=l.simulation_run_id
 JOIN public.clubs c ON c.id=s.team_id
 JOIN auth.users u ON u.id=c.owner_user_id
 WHERE l.stage_id=p_stage_id AND l.simulation_run_id=p_run_id
 AND l.published_game_at<=game_now AND l.published_game_at+interval '10 days'>game_now
 AND p.results_published IS TRUE AND p.calculation_status='done' AND p.completion_status='done' AND p.is_cancelled IS FALSE
 AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_results x WHERE x.stage_id=l.stage_id AND x.race_id=l.race_id AND x.simulation_run_id IS DISTINCT FROM l.simulation_run_id)
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs j WHERE j.stage_id=l.stage_id AND j.team_id=s.team_id AND j.simulation_run_id=l.simulation_run_id AND j.report_version=1)
 ORDER BY s.team_id,l.race_id,l.stage_id,l.simulation_run_id,l.published_game_at+interval '10 days'
 LIMIT 10
 ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;
 RETURN n;
END $$;
REVOKE ALL ON FUNCTION public.enqueue_stage_reports_from_publication_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.enqueue_stage_reports_from_publication_v1(uuid,uuid) TO service_role;
COMMIT;
