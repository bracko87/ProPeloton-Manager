-- Review candidate only. Not wired into global scheduler.
BEGIN;
CREATE TABLE ppm_global_background_private.stage_report_dispatch_gate (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 next_at timestamptz NOT NULL DEFAULT '-infinity',
 cleanup_day date
);
INSERT INTO ppm_global_background_private.stage_report_dispatch_gate DEFAULT VALUES;
REVOKE ALL ON ppm_global_background_private.stage_report_dispatch_gate FROM PUBLIC,anon,authenticated;
CREATE FUNCTION ppm_global_background_private.reserve_stage_report_dispatch_v1()
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0)) THEN RETURN false; END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() AND NOT block_critical) THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending') THEN RETURN false; END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_until>clock_timestamp()) THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE status='pending' AND ((expires_game_at>game_now AND attempts<3 AND next_attempt_at<=clock_timestamp()) OR lease_until<=clock_timestamp())) THEN RETURN false; END IF;
 UPDATE ppm_global_background_private.stage_report_dispatch_gate SET next_at=clock_timestamp()+interval '2 minutes' WHERE singleton AND next_at<=clock_timestamp();
 RETURN FOUND;
END $$;
CREATE FUNCTION ppm_global_background_private.cleanup_stage_reports_daily_v1()
RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp; n integer; m integer; k integer;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0)) THEN RETURN 0; END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN 0; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN 0; END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN 0; END IF;
 UPDATE ppm_global_background_private.stage_report_dispatch_gate SET cleanup_day=game_now::date WHERE singleton AND (cleanup_day IS NULL OR cleanup_day<game_now::date);
 IF NOT FOUND THEN RETURN 0; END IF;
 DELETE FROM public.race_stage_team_reports WHERE id IN (SELECT id FROM public.race_stage_team_reports WHERE expires_game_at<=game_now ORDER BY expires_game_at,id LIMIT 100 FOR UPDATE SKIP LOCKED);
 GET DIAGNOSTICS n=ROW_COUNT;
 DELETE FROM public.race_stage_team_report_jobs WHERE id IN (SELECT id FROM public.race_stage_team_report_jobs WHERE expires_game_at<=game_now AND (lease_until IS NULL OR lease_until<=clock_timestamp()) ORDER BY expires_game_at,id LIMIT 100 FOR UPDATE SKIP LOCKED);
 GET DIAGNOSTICS m=ROW_COUNT;
 DELETE FROM private.stage_report_coin_unlock_v2 WHERE (user_id,stage_id,team_id,simulation_run_id,report_version) IN (SELECT user_id,stage_id,team_id,simulation_run_id,report_version FROM private.stage_report_coin_unlock_v2 WHERE expires_game_at<=game_now ORDER BY expires_game_at LIMIT 100 FOR UPDATE SKIP LOCKED);
 GET DIAGNOSTICS k=ROW_COUNT;
 RETURN n+m+k;
END $$;
REVOKE ALL ON FUNCTION ppm_global_background_private.reserve_stage_report_dispatch_v1() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION ppm_global_background_private.cleanup_stage_reports_daily_v1() FROM PUBLIC,anon,authenticated;
COMMIT;
