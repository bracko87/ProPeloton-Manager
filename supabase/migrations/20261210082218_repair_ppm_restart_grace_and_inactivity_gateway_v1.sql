CREATE OR REPLACE FUNCTION private.ppm_cron_reset_first_due_grace_v1(p_job_name text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
WITH gate AS (
  SELECT updated_at AS resumed_at FROM private.game_world_reset_maintenance_gate_v1
  WHERE id=true AND NOT locked AND updated_at IS NOT NULL
    AND updated_at >= now()-interval '2 days'
), supported(job_name,expected_schedule,minute_of_hour,hour_step,fixed_hour) AS (
  VALUES
    ('weekly-rider-wages-check','0 */12 * * *',0,12,0),
    ('weekly-staff-wages-check','5 */12 * * *',5,12,0),
    ('process-birthday-gifts-daily-1200-utc','0 12 * * *',0,24,12),
    ('process-team-inactivity-daily-0600-utc','0 6 * * *',0,24,6),
    ('import-cycling-world-news-every-6-hours','17 */6 * * *',17,6,0)
), base AS (
  SELECT g.resumed_at, s.minute_of_hour,s.hour_step,s.fixed_hour,
    (SELECT max(d.start_time) FROM cron.job_run_details d WHERE d.jobid=j.jobid) AS last_run
  FROM gate g JOIN supported s ON s.job_name=p_job_name
  JOIN cron.job j ON j.jobname=s.job_name AND j.active AND j.schedule=s.expected_schedule
  WHERE EXISTS (SELECT 1 FROM private.game_world_reset_cron_snapshot_v1 snap
    WHERE snap.job_id=j.jobid AND snap.job_name=j.jobname AND snap.originally_active
      AND snap.recorded_at<=g.resumed_at)
), due AS (
  SELECT b.*, (SELECT min(slot) FROM pg_catalog.generate_series(
    (date_trunc('day',b.resumed_at AT TIME ZONE 'UTC') AT TIME ZONE 'UTC')
      +make_interval(hours=>b.fixed_hour,mins=>b.minute_of_hour),
    b.resumed_at+interval '2 days',make_interval(hours=>b.hour_step)) AS series(slot)
    WHERE slot>=b.resumed_at) AS first_due_at
  FROM base b
)
SELECT coalesce((SELECT coalesce(last_run,'-infinity'::timestamptz)<resumed_at
  AND now()<first_due_at+interval '15 minutes' FROM due),false)
$function$;

DO $auth$
DECLARE
  v_command text; v_token text; v_payload text; v_claims jsonb; v_job_id bigint;
BEGIN
  SELECT jobid,command INTO v_job_id,v_command FROM cron.job
    WHERE jobname='process-team-inactivity-daily-0600-utc';
  IF v_job_id IS NULL THEN
    IF EXISTS (SELECT 1 FROM private.ppm_december_2026_release_control_v1 WHERE id=true)
    THEN RAISE EXCEPTION 'Inactivity scheduler missing'; END IF;
    RETURN;
  END IF;
  IF v_command ILIKE '%Authorization%' THEN RETURN; END IF;
  IF strpos(v_command,'''Content-Type'', ''application/json'',')=0
     OR v_command NOT ILIKE '%x-inactivity-secret%'
     OR v_command NOT ILIKE '%/functions/v1/process-team-inactivity%' THEN
    RAISE EXCEPTION 'Unexpected inactivity scheduler configuration';
  END IF;
  SELECT (regexp_match(command,$re$'Authorization'\s*,\s*'Bearer ([A-Za-z0-9._-]+)'$re$))[1]
    INTO v_token FROM cron.job WHERE jobname='import-cycling-world-news-every-6-hours';
  IF v_token IS NULL THEN RAISE EXCEPTION 'Existing project gateway token not found'; END IF;
  v_payload:=split_part(v_token,'.',2);
  v_claims:=convert_from(decode(translate(v_payload,'-_','+/')||repeat('=',(4-length(v_payload)%4)%4),'base64'),'UTF8')::jsonb;
  IF v_claims->>'role' IS DISTINCT FROM 'anon'
    OR v_claims->>'ref' IS NULL OR strpos(v_command,'https://'||(v_claims->>'ref')||'.supabase.co/')=0
    OR coalesce(to_timestamp((v_claims->>'exp')::double precision)<=now()+interval '1 day',true)
  THEN RAISE EXCEPTION 'Existing token is not a valid project-scoped anon credential'; END IF;
  v_command:=replace(v_command,'''Content-Type'', ''application/json'',',
    format('''Content-Type'', ''application/json'', ''Authorization'', %L,','Bearer '||v_token));
  PERFORM cron.alter_job(job_id:=v_job_id,command:=v_command);
END;
$auth$;
