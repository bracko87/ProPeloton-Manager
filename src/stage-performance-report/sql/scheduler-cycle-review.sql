-- Review candidate only. Caller must run after existing critical automation.
-- Returns dispatch intent; transport and scheduler wiring remain separate.
BEGIN;
CREATE FUNCTION ppm_global_background_private.stage_report_cycle_v1()
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0)) THEN RETURN 'busy'; END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN 'deferred'; END IF;
 IF NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() AND NOT block_critical) THEN RETURN 'deferred'; END IF;
 IF EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending') THEN RETURN 'deferred'; END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN 'deferred'; END IF;
 IF ppm_global_background_private.cleanup_stage_reports_daily_v1()>0 THEN RETURN 'cleaned'; END IF;
 -- No stage discovery or eager report jobs. Only explicit player requests create jobs.
 IF ppm_global_background_private.reserve_stage_report_dispatch_v1() THEN RETURN 'dispatch'; END IF;
 RETURN 'idle';
END $$;
CREATE INDEX stage_report_publication_game_clock_idx ON public.race_stage_report_publication_clock(published_game_at,stage_id,simulation_run_id);
REVOKE ALL ON FUNCTION ppm_global_background_private.stage_report_cycle_v1() FROM PUBLIC,anon,authenticated;
COMMIT;
