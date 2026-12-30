-- Review candidate only. No production installation.
BEGIN;
CREATE FUNCTION public.read_my_stage_report_v1(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE game_now timestamp; result jsonb; uid uuid;
BEGIN
 uid:=auth.uid();
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=p_team_id AND c.owner_user_id=uid AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT jsonb_build_object('status','ready','report',r.report_data,'expiresGameAt',r.expires_game_at) INTO result
 FROM public.race_stage_team_reports r
 WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.report_version=1 AND r.expires_game_at>game_now
 AND EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=r.stage_id AND s.race_id=r.race_id AND s.team_id=r.team_id AND s.simulation_run_id=r.simulation_run_id)
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=r.stage_id AND s.race_id=r.race_id AND s.simulation_run_id IS DISTINCT FROM r.simulation_run_id)
 ORDER BY r.created_at DESC LIMIT 1;
 RETURN coalesce(result,jsonb_build_object('status','unavailable'));
END $$;
REVOKE ALL ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) TO authenticated;
COMMIT;
