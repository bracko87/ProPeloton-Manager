-- Review only. Verify current run_cycle definition before applying.
BEGIN;
CREATE OR REPLACE FUNCTION ppm_global_background_private.run_cycle()
RETURNS text LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $$
DECLARE t text; daily jsonb; v29 text; report_status text;
BEGIN
 IF ppm_global_background_private.daily_due() THEN
   daily:=public.process_forward_daily_automation_safe_v2();
   RETURN 'daily:'||coalesce(daily->>'status','unknown');
 END IF;
 t:=ppm_global_background_private.tick();
 IF t IN ('idle','critical_reserved') THEN
   v29:=private.ppm_v29_run_scheduled_v1();
   -- Preserve existing V29 behavior; dispatch only on a verified idle outcome.
   -- Until the V29 idle return contract is verified, this branch fails closed.
   IF t='idle' AND v29='idle' AND current_setting('ppm.stage_report_enabled',true)='on' THEN
     BEGIN
       report_status:=ppm_global_background_private.dispatch_stage_report_v1();
     EXCEPTION WHEN OTHERS THEN
       report_status:='unavailable';
     END;
     RETURN 'background:'||t||';v29:'||v29||';report:'||report_status;
   END IF;
   RETURN 'background:'||t||';v29:'||v29;
 END IF;
 RETURN 'background:'||t;
END $$;
COMMIT;
