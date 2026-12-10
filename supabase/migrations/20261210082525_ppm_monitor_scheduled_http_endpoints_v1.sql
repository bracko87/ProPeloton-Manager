CREATE TABLE IF NOT EXISTS private.ppm_scheduled_http_runs_v1 (
 request_id bigint PRIMARY KEY,
 job_name text NOT NULL CHECK (job_name IN ('process-team-inactivity-daily-0600-utc','import-cycling-world-news-every-6-hours')),
 dispatched_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 checked_at timestamptz,
 status_code integer,
 outcome text CHECK(outcome IN ('success','failed')),
 details jsonb
);
REVOKE ALL ON private.ppm_scheduled_http_runs_v1 FROM PUBLIC,anon,authenticated;
ALTER TABLE private.ppm_scheduled_http_runs_v1 ENABLE ROW LEVEL SECURITY;
CREATE INDEX IF NOT EXISTS ppm_scheduled_http_runs_pending_v1 ON private.ppm_scheduled_http_runs_v1(dispatched_at) WHERE checked_at IS NULL;

CREATE OR REPLACE FUNCTION private.ppm_dispatch_scheduled_http_v1(p_job_name text)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE v_url text; v_token text; v_secret text; v_headers jsonb; v_request bigint;
BEGIN
 IF p_job_name NOT IN ('process-team-inactivity-daily-0600-utc','import-cycling-world-news-every-6-hours') THEN
   RAISE EXCEPTION 'Unsupported HTTP schedule';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM cron.job WHERE jobname=p_job_name AND active) THEN
   RAISE EXCEPTION 'Inactive HTTP schedule';
 END IF;
 SELECT decrypted_secret INTO v_url FROM vault.decrypted_secrets WHERE name='ppm_scheduled_http_project_url_v1';
 SELECT decrypted_secret INTO v_token FROM vault.decrypted_secrets WHERE name='ppm_scheduled_http_anon_jwt_v1';
 IF p_job_name='process-team-inactivity-daily-0600-utc' THEN
   SELECT decrypted_secret INTO v_secret FROM vault.decrypted_secrets WHERE name='ppm_team_inactivity_cron_secret_v2';
   v_url:=v_url||'/functions/v1/process-team-inactivity';
   v_headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||v_token,'x-inactivity-secret',v_secret);
 ELSE
   SELECT decrypted_secret INTO v_secret FROM vault.decrypted_secrets WHERE name='ppm_cycling_news_import_secret_v1';
   v_url:=v_url||'/functions/v1/import-cycling-world-new';
   v_headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||v_token,'x-import-secret',v_secret);
 END IF;
 IF v_url IS NULL OR v_token IS NULL OR v_secret IS NULL THEN RAISE EXCEPTION 'HTTP schedule credential missing'; END IF;
 v_request:=net.http_post(url:=v_url,body:='{}'::jsonb,headers:=v_headers,timeout_milliseconds:=120000);
 INSERT INTO private.ppm_scheduled_http_runs_v1(request_id,job_name) VALUES(v_request,p_job_name);
 RETURN v_request;
END $function$;
REVOKE ALL ON FUNCTION private.ppm_dispatch_scheduled_http_v1(text) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.ppm_check_scheduled_http_v1()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE r record; v_body jsonb; v_success boolean; v_reason text; v_details jsonb; v_count integer:=0;
BEGIN
 IF NOT pg_try_advisory_xact_lock(723910,122610) THEN RETURN 0; END IF;
 FOR r IN
   SELECT t.request_id,t.job_name,t.dispatched_at,h.status_code,h.timed_out,h.error_msg,h.content,h.id AS response_id
   FROM private.ppm_scheduled_http_runs_v1 t LEFT JOIN net._http_response h ON h.id=t.request_id
   WHERE t.checked_at IS NULL AND (h.id IS NOT NULL OR t.dispatched_at<now()-interval '5 minutes')
   ORDER BY t.request_id
 LOOP
   v_body:=NULL;
   BEGIN v_body:=r.content::jsonb; EXCEPTION WHEN OTHERS THEN v_body:=NULL; END;
   v_success:=coalesce(r.status_code BETWEEN 200 AND 299,false) AND NOT coalesce(r.timed_out,false)
     AND r.error_msg IS NULL AND CASE WHEN r.job_name='process-team-inactivity-daily-0600-utc'
     THEN coalesce(v_body->>'ok'='true',false) AND coalesce(v_body->>'status'='completed',false)
       AND coalesce(v_body->'summary'->>'failedEmails','0')='0'
     ELSE coalesce(v_body->>'status'='ok',false) END;
   v_reason:=CASE WHEN v_success THEN 'HTTP endpoint completed successfully'
      WHEN r.response_id IS NULL THEN 'No HTTP response within five minutes'
      WHEN coalesce(r.timed_out,false) THEN 'HTTP request timed out'
      WHEN r.status_code IS NULL THEN 'HTTP transport failure'
      WHEN r.status_code NOT BETWEEN 200 AND 299 THEN 'HTTP endpoint rejected request ('||r.status_code||')'
      ELSE 'HTTP endpoint returned an unsuccessful or partial application result' END;
   v_details:=jsonb_build_object('job_name',r.job_name,'request_id',r.request_id,'http_status',r.status_code,'reason',v_reason);
   UPDATE private.ppm_scheduled_http_runs_v1 SET checked_at=clock_timestamp(),status_code=r.status_code,
     outcome=CASE WHEN v_success THEN 'success' ELSE 'failed' END,details=v_details WHERE request_id=r.request_id;
   IF NOT EXISTS(SELECT 1 FROM private.ppm_scheduled_http_runs_v1 t WHERE t.job_name=r.job_name AND t.request_id>r.request_id AND t.checked_at IS NOT NULL) THEN
     IF v_success THEN
       PERFORM public.resolve_system_incident_by_dedupe_v1('cron-http:'||r.job_name,v_reason);
     ELSE
       PERFORM public.raise_system_incident_v1('cron:'||r.job_name,
         CASE WHEN r.job_name='process-team-inactivity-daily-0600-utc' THEN 'high' ELSE 'warning' END,
         'Scheduled HTTP process failed',v_reason,'cron-http:'||r.job_name,v_details);
     END IF;
   END IF;
   v_count:=v_count+1;
 END LOOP;
 DELETE FROM private.ppm_scheduled_http_runs_v1 WHERE checked_at<now()-interval '90 days';
 RETURN v_count;
END $function$;
REVOKE ALL ON FUNCTION private.ppm_check_scheduled_http_v1() FROM PUBLIC,anon,authenticated;

DO $configure$
DECLARE v_news text; v_news_id bigint; v_inact_id bigint; v_url text; v_token text; v_secret text; v_payload text; v_claims jsonb;
BEGIN
 SELECT jobid,command INTO v_news_id,v_news FROM cron.job WHERE jobname='import-cycling-world-news-every-6-hours';
 SELECT jobid INTO v_inact_id FROM cron.job WHERE jobname='process-team-inactivity-daily-0600-utc';
 IF v_news_id IS NULL AND v_inact_id IS NULL THEN RETURN; END IF;
 IF v_news_id IS NULL OR v_inact_id IS NULL THEN RAISE EXCEPTION 'Expected both HTTP schedules'; END IF;
 IF NOT EXISTS(SELECT 1 FROM vault.secrets WHERE name='ppm_scheduled_http_anon_jwt_v1') THEN
   v_url:=(regexp_match(v_news,$re$(https://[a-z0-9]+\.supabase\.co)/functions/v1/import-cycling-world-new$re$))[1];
   v_token:=(regexp_match(v_news,$re$'Authorization'\s*,\s*'Bearer ([A-Za-z0-9._-]+)'$re$))[1];
   v_secret:=(regexp_match(v_news,$re$'x-import-secret'\s*,\s*'([^']+)'$re$))[1];
   IF v_url IS NULL OR v_token IS NULL OR v_secret IS NULL THEN RAISE EXCEPTION 'Existing news schedule configuration could not be validated'; END IF;
   v_payload:=split_part(v_token,'.',2);
   v_claims:=convert_from(decode(translate(v_payload,'-_','+/')||repeat('=',(4-length(v_payload)%4)%4),'base64'),'UTF8')::jsonb;
   IF v_claims->>'role' IS DISTINCT FROM 'anon' OR v_claims->>'ref' IS NULL
      OR v_url IS DISTINCT FROM 'https://'||(v_claims->>'ref')||'.supabase.co'
      OR coalesce(to_timestamp((v_claims->>'exp')::double precision)<=now()+interval '1 day',true)
   THEN RAISE EXCEPTION 'Invalid project-scoped anon gateway credential'; END IF;
   PERFORM vault.create_secret(v_url,'ppm_scheduled_http_project_url_v1','Project endpoint for scheduled HTTP jobs');
   PERFORM vault.create_secret(v_token,'ppm_scheduled_http_anon_jwt_v1','Project anon JWT for scheduled HTTP gateway');
   PERFORM vault.create_secret(v_secret,'ppm_cycling_news_import_secret_v1','Existing cycling news import credential');
 END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name IN ('ppm_scheduled_http_project_url_v1','ppm_scheduled_http_anon_jwt_v1','ppm_cycling_news_import_secret_v1','ppm_team_inactivity_cron_secret_v2'))<>4 THEN
   RAISE EXCEPTION 'Scheduled HTTP configuration incomplete';
 END IF;
 PERFORM cron.alter_job(job_id:=v_inact_id,command:='select private.ppm_dispatch_scheduled_http_v1(''process-team-inactivity-daily-0600-utc'');');
 PERFORM cron.alter_job(job_id:=v_news_id,command:='select private.ppm_dispatch_scheduled_http_v1(''import-cycling-world-news-every-6-hours'');');
 IF NOT EXISTS(SELECT 1 FROM cron.job WHERE jobname='ppm-scheduled-http-response-monitor-v1') THEN
   PERFORM cron.schedule('ppm-scheduled-http-response-monitor-v1','*/5 * * * *','select private.ppm_check_scheduled_http_v1();');
 END IF;
END $configure$;
