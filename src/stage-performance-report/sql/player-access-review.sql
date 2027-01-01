-- PRIVATE REVIEW ONLY. Apply to isolated DB or explicitly approved cached-read pilot.
-- No engine snapshot access, queue creation, polling, or report generation in this RPC.
BEGIN;
CREATE FUNCTION public.read_my_stage_report_v1(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE game_now timestamp; result jsonb; uid uuid; official_run uuid; official_race uuid;
BEGIN
 uid:=auth.uid();
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=p_team_id AND c.owner_user_id=uid AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT a.simulation_run_id,a.race_id INTO official_run,official_race
 FROM public.race_stage_automation_state a WHERE a.stage_id=p_stage_id
 AND a.last_status='published' AND a.last_published_at IS NOT NULL
 AND a.details->'results_published'='true'::jsonb
 AND a.details->'official_outputs_persisted'='true'::jsonb
 AND a.details->'publication_pending'='false'::jsonb;
 IF official_run IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT jsonb_build_object('status','ready','report',r.report_data,'expiresGameAt',r.expires_game_at) INTO result
 FROM public.race_stage_team_reports r
 WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=official_run
 AND r.race_id=official_race AND r.report_version=1 AND r.expires_game_at>game_now;
 RETURN coalesce(result,jsonb_build_object('status','unavailable'));
END $$;
REVOKE ALL ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) TO authenticated;
COMMIT;
