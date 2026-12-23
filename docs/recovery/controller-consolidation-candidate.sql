-- Review only: validate recovery ordering before production.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $patch$
DECLARE
 d text := pg_get_functiondef('public.universal_race_calculation_guard_v1()'::regprocedure);
 a text := $a$  begin
    perform public.race_engine_due_stage_watchdog_run_v1();
  exception when others then
    null;
  end;$a$;
 b text := $b$  begin
    v_survival := public.universal_race_stage_survival_recover_v1();
  exception when others then
    v_survival := jsonb_build_object('status','error','message',sqlerrm);
  end;$b$;
BEGIN
 IF position('Quarantine exclusion v1' in d)=0 OR (length(d)-length(replace(d,a,'')))/length(a)<>1 OR (length(d)-length(replace(d,b,'')))/length(b)<>1 THEN RAISE EXCEPTION 'Unexpected guard definition'; END IF;
 IF (SELECT count(*) FROM cron.job WHERE active AND ((jobid=60 AND schedule='*/15 * * * *') OR (jobid IN (61,133) AND schedule='*/5 * * * *')))=3 THEN
 EXECUTE replace(replace(d,a,'  -- Independent deadline watchdog v1'),b,'  v_survival := jsonb_build_object(''status'',''independently_scheduled'');');
 PERFORM cron.alter_job(60::bigint,schedule:='1-59/5 * * * *');
 PERFORM cron.alter_job(61::bigint,schedule:='2-59/5 * * * *');
 PERFORM cron.alter_job(133::bigint,schedule:='3-59/5 * * * *');
 ELSE RAISE EXCEPTION 'Unexpected cron configuration'; END IF;
END;
$patch$;
COMMIT;
-- Rollback: restore exact prior function definition and schedules 60 */15, 61 */5, 133 */5 in one transaction.
