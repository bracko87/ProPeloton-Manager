-- Review candidate only. Requires retention and lease schema candidates.
BEGIN;
CREATE FUNCTION public.claim_stage_report_job_v1()
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN jsonb_build_object('status','busy'); END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,
 attempts=least(attempts+1,3),
 status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,
 next_attempt_at=clock_timestamp()+interval '5 minutes'
 WHERE lease_token IS NOT NULL AND lease_until<=clock_timestamp();
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL) THEN RETURN jsonb_build_object('status','busy'); END IF;
 SELECT * INTO j FROM public.race_stage_team_report_jobs
 WHERE status='pending' AND attempts<3 AND next_attempt_at<=clock_timestamp() AND expires_game_at>game_now
 ORDER BY next_attempt_at,id LIMIT 1 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','idle'); END IF;
 -- Attempts are charged on failure/recovery, not on claim, to preserve pending constraint.
 UPDATE public.race_stage_team_report_jobs SET lease_token=gen_random_uuid(),lease_until=clock_timestamp()+interval '60 seconds'
 WHERE id=j.id RETURNING * INTO j;
 RETURN jsonb_build_object('status','claimed','job',to_jsonb(j));
END $$;
-- Abandoned leases consume one retry attempt.
REVOKE ALL ON FUNCTION public.claim_stage_report_job_v1() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.claim_stage_report_job_v1() TO service_role;
COMMIT;
