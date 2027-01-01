-- Private review only. Never count optimization/race deferrals as failures.
BEGIN;
CREATE FUNCTION public.defer_stage_report_job_v1(p_job_id uuid,p_token uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF p_token IS NULL THEN RETURN jsonb_build_object('status','stale'); END IF;
 UPDATE public.race_stage_team_report_jobs
 SET lease_token=NULL,lease_until=NULL,next_attempt_at=clock_timestamp()+interval '5 minutes'
 WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp();
 RETURN jsonb_build_object('status',CASE WHEN FOUND THEN 'deferred' ELSE 'stale' END);
END $$;
REVOKE ALL ON FUNCTION public.defer_stage_report_job_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.defer_stage_report_job_v1(uuid,uuid) TO service_role;
COMMIT;
