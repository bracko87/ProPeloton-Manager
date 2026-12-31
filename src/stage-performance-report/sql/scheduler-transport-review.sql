-- Review candidate only. Requires verified Vault configuration and gateway authentication.
BEGIN;
CREATE FUNCTION ppm_global_background_private.dispatch_stage_report_v1()
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE endpoint text; worker_secret text; gateway_token text; request_id bigint; outcome text;
BEGIN
 -- Explicit opt-in; absent configuration leaves the feature disabled.
 IF current_setting('ppm.stage_report_enabled',true) IS DISTINCT FROM 'on' THEN RETURN 'disabled'; END IF;
 SELECT decrypted_secret INTO endpoint FROM vault.decrypted_secrets WHERE name='ppm_stage_report_worker_url';
 SELECT decrypted_secret INTO worker_secret FROM vault.decrypted_secrets WHERE name='ppm_stage_report_worker_secret';
 SELECT decrypted_secret INTO gateway_token FROM vault.decrypted_secrets WHERE name='ppm_stage_report_gateway_token';
 IF endpoint IS DISTINCT FROM 'https://okuravitxocyevkexfgi.supabase.co/functions/v1/stage-performance-report-worker'
 OR coalesce(length(worker_secret),0)<32 OR coalesce(length(gateway_token),0)=0 THEN RETURN 'unconfigured'; END IF;
 outcome:=ppm_global_background_private.stage_report_cycle_v1();
 IF outcome IS DISTINCT FROM 'dispatch' THEN RETURN outcome; END IF;
 SELECT net.http_post(url=>endpoint,body=>'{}'::jsonb,headers=>jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||gateway_token,'x-stage-report-worker-secret',worker_secret),timeout_milliseconds=>65000) INTO request_id;
 RETURN CASE WHEN request_id IS NULL THEN 'dispatch_unavailable' ELSE 'queued' END;
END $$;
REVOKE ALL ON FUNCTION ppm_global_background_private.dispatch_stage_report_v1() FROM PUBLIC,anon,authenticated;
COMMIT;
-- Scheduler integration must invoke only after existing daily and V29 priorities.
-- Never log headers, Vault values, or net request queue contents.
