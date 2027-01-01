-- Private review only. No scheduler wiring or race-source writes.
BEGIN;
CREATE TABLE private.stage_report_click_gate_v1 (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 next_at timestamptz NOT NULL DEFAULT '-infinity'
);
INSERT INTO private.stage_report_click_gate_v1 DEFAULT VALUES;
ALTER TABLE private.stage_report_click_gate_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_click_gate_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.claim_clicked_stage_report_v1(p_stage_id uuid,p_team_id uuid,p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
BEGIN
 IF p_user_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id
  WHERE c.id=p_team_id AND c.owner_user_id=p_user_id AND c.deleted_at IS NULL
  AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE
 ) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF private.stage_report_team_enabled_v2(p_team_id) IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 OR ppm_global_background_private.background_allowed() IS DISTINCT FROM true
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 -- block_critical persists after optional cooldown; next_at and pending_buffer are authoritative.
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() )
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,
 attempts=least(attempts+1,3),status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,
 next_attempt_at=clock_timestamp()+interval '5 minutes'
 WHERE lease_token IS NOT NULL AND lease_until<=clock_timestamp();
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL)
 THEN RETURN jsonb_build_object('status','busy'); END IF;
 SELECT x.* INTO j FROM public.race_stage_team_report_jobs x
 JOIN public.race_stage_automation_state s ON s.stage_id=x.stage_id AND s.race_id=x.race_id AND s.simulation_run_id=x.simulation_run_id
 WHERE x.stage_id=p_stage_id AND x.team_id=p_team_id AND x.status='pending' AND x.attempts<3
 AND x.next_attempt_at<=clock_timestamp() AND x.expires_game_at>game_now
 AND s.last_status='published' AND s.last_published_at IS NOT NULL
 AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb
 AND s.details->'publication_pending'='false'::jsonb
 LIMIT 1 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','idle'); END IF;
 UPDATE private.stage_report_click_gate_v1 SET next_at=clock_timestamp()+interval '2 minutes'
 WHERE singleton AND next_at<=clock_timestamp();
 IF NOT FOUND THEN RETURN jsonb_build_object('status','deferred'); END IF;
 -- Bounded cleanup only during an admitted click, never on a timer.
 DELETE FROM public.race_stage_team_reports WHERE id IN (SELECT id FROM public.race_stage_team_reports WHERE expires_game_at<=game_now ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM public.race_stage_team_report_jobs WHERE id IN (SELECT id FROM public.race_stage_team_report_jobs WHERE expires_game_at<=game_now AND lease_token IS NULL ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM private.stage_report_coin_unlock_v2 WHERE (user_id,stage_id,team_id,simulation_run_id,report_version) IN (SELECT user_id,stage_id,team_id,simulation_run_id,report_version FROM private.stage_report_coin_unlock_v2 WHERE expires_game_at<=game_now ORDER BY expires_game_at LIMIT 10 FOR UPDATE SKIP LOCKED);
 UPDATE public.race_stage_team_report_jobs SET lease_token=gen_random_uuid(),lease_until=clock_timestamp()+interval '60 seconds'
 WHERE id=j.id RETURNING * INTO j;
 RETURN jsonb_build_object('status','claimed','job',to_jsonb(j));
END $$;
REVOKE ALL ON FUNCTION public.claim_clicked_stage_report_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_clicked_stage_report_v1(uuid,uuid,uuid) TO service_role;
-- Trusted server worker only; token and job-scope checks remain inside both functions.
ALTER FUNCTION public.load_stage_report_evidence_v1(uuid,uuid) SECURITY DEFINER;
ALTER FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.defer_stage_report_job_v1(uuid,uuid) SECURITY DEFINER;
REVOKE ALL ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid),public.finish_stage_report_job_v1(uuid,uuid,jsonb),public.defer_stage_report_job_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid),public.finish_stage_report_job_v1(uuid,uuid,jsonb),public.defer_stage_report_job_v1(uuid,uuid) TO service_role;
COMMIT;
