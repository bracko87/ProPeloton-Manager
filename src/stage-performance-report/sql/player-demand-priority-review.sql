-- PRIVATE REVIEW ONLY. Not a migration; never run automatically.
BEGIN;
SET LOCAL lock_timeout='1s';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0)) OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RAISE EXCEPTION 'report lane busy'; END IF;
 IF EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE allow_all) OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2) OR EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL) THEN RAISE EXCEPTION 'pilot guard failed'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_clicked_stage_report_v1(uuid,uuid,uuid)'::regprocedure) NOT IN ('662fc348caa33704db5a03f55b35652f','4ea38f367d02b4831a3c1bc71b1cc292') THEN RAISE EXCEPTION 'unexpected claim_clicked_stage_report_v1 body'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.load_stage_report_evidence_v1(uuid,uuid)'::regprocedure) NOT IN ('f022e29e47c2841053a4521a895e4e0a','88aca95ff3c44ab78d473bffe12429e0') THEN RAISE EXCEPTION 'unexpected load_stage_report_evidence_v1 body'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.finish_stage_report_job_v1(uuid,uuid,jsonb)'::regprocedure) NOT IN ('86cde6ba29073668f10d1e57457fdd7b','414a33e6838d4599669c1cdc796dfc06') THEN RAISE EXCEPTION 'unexpected finish_stage_report_job_v1 body'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.defer_stage_report_job_v1(uuid,uuid)'::regprocedure) NOT IN ('9bf8187d5b3facb503b5f137807e6280','603565aa47eee4f3f4b6b5b05abf6fbe') THEN RAISE EXCEPTION 'unexpected defer_stage_report_job_v1 body'; END IF;
END $guard$;
CREATE FUNCTION private.stage_report_demand_admission_v1(p_team_id uuid,p_run_id uuid) RETURNS integer
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $fn$
BEGIN
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time()) THEN RETURN 0; END IF;
 IF NOT EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp()) AND NOT EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending') THEN RETURN 1; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id) OR EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE allow_all) THEN RETURN 0; END IF;
 IF EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 e LEFT JOIN cron.job c ON c.jobid=e.jobid AND c.active WHERE e.status='pending' AND e.ready_at<=clock_timestamp() AND (c.jobname IS NULL OR c.jobname NOT IN ('game-control-center-hourly-telemetry','gcc-live-analytics') OR e.scheduled_at IS NULL OR least(e.scheduled_at,e.ready_at)<clock_timestamp()-interval '10 minutes')) THEN RETURN 0; END IF;
 IF EXISTS(SELECT 1 FROM ppm_global_background_private.requests r WHERE r.status='pending' AND (r.kind IS NULL OR r.kind NOT IN ('market_alerts','staff_advisory') OR r.ready_at IS NULL OR r.enqueued_at IS NULL OR least(r.ready_at,r.enqueued_at)<clock_timestamp()-interval '10 minutes')) THEN RETURN 0; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_simulation_runs r WHERE r.id=p_run_id AND r.status='completed' AND pg_column_size(r.result_summary_json)<=1048576) THEN RETURN 0; END IF;
 RETURN 2;
END $fn$;
REVOKE ALL ON FUNCTION private.stage_report_demand_admission_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.claim_clicked_stage_report_v1(p_stage_id uuid,p_team_id uuid,p_user_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp; admission integer;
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
 
 -- block_critical persists after optional cooldown; next_at and pending_buffer are authoritative.
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() )
 
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 -- Expired lease recovery is maintenance: never run it ahead of pending game work.
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL AND lease_until<=clock_timestamp()) AND private.stage_report_demand_admission_v1(p_team_id,NULL)<>1 THEN RETURN jsonb_build_object('status','deferred'); END IF;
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
 admission:=private.stage_report_demand_admission_v1(j.team_id,j.simulation_run_id);
 IF admission=0 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 UPDATE private.stage_report_click_gate_v1 SET next_at=clock_timestamp()+CASE WHEN admission=2 THEN interval '2 minutes' ELSE interval '5 seconds' END
 WHERE singleton AND next_at<=clock_timestamp();
 IF NOT FOUND THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF admission=1 THEN
 -- Bounded cleanup only during an admitted click, never on a timer.
 DELETE FROM public.race_stage_team_reports WHERE id IN (SELECT id FROM public.race_stage_team_reports WHERE expires_game_at<=game_now ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM public.race_stage_team_report_jobs WHERE id IN (SELECT id FROM public.race_stage_team_report_jobs WHERE expires_game_at<=game_now AND lease_token IS NULL ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM private.stage_report_coin_unlock_v2 WHERE (user_id,stage_id,team_id,simulation_run_id,report_version) IN (SELECT user_id,stage_id,team_id,simulation_run_id,report_version FROM private.stage_report_coin_unlock_v2 WHERE expires_game_at<=game_now ORDER BY expires_game_at LIMIT 10 FOR UPDATE SKIP LOCKED);
 END IF;
 UPDATE public.race_stage_team_report_jobs SET lease_token=gen_random_uuid(),lease_until=clock_timestamp()+interval '60 seconds'
 WHERE id=j.id RETURNING * INTO j;
 RETURN jsonb_build_object('status','claimed','job',to_jsonb(j));
END $fn$;
CREATE OR REPLACE FUNCTION public.load_stage_report_evidence_v1(p_job_id uuid,p_token uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; s jsonb; u jsonb; p jsonb; rr jsonb; inc jsonb; phases jsonb:='{}'; k text; key text; v jsonb; scoped jsonb; game_now timestamp; admission integer;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 
 OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 SELECT * INTO j FROM public.race_stage_team_report_jobs WHERE id=p_job_id AND lease_token=p_token AND lease_until>clock_timestamp() AND status='pending' AND expires_game_at>game_now;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 admission:=private.stage_report_demand_admission_v1(j.team_id,j.simulation_run_id);
 IF admission=0 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF admission=2 THEN UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '2 minutes') WHERE singleton; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users a ON a.id=c.owner_user_id WHERE c.id=j.team_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND a.is_anonymous IS FALSE) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT to_jsonb(x) INTO p FROM (SELECT stage_id,calculation_run_id,calculation_status,completion_status,results_published,results_published_at_real FROM public.race_operations_stage_status_v1 WHERE stage_id=j.stage_id AND race_id=j.race_id AND calculation_run_id=j.simulation_run_id AND results_published IS TRUE AND completion_status='done' AND calculation_status='done' AND is_cancelled IS FALSE) x;
 IF p IS NULL OR EXISTS(SELECT 1 FROM public.race_stage_results WHERE race_id=j.race_id AND stage_id=j.stage_id AND simulation_run_id IS DISTINCT FROM j.simulation_run_id) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT jsonb_agg(to_jsonb(x)) INTO rr FROM (SELECT race_id,stage_id,simulation_run_id,team_id,rider_id,rider_name_snapshot,rank,status,elapsed_seconds,gap_seconds,finish_points,sprint_points,mountain_points FROM public.race_stage_results WHERE race_id=j.race_id AND stage_id=j.stage_id AND team_id=j.team_id AND simulation_run_id=j.simulation_run_id) x;
 IF rr IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT result_summary_json::jsonb INTO s FROM public.race_stage_simulation_runs WHERE id=j.simulation_run_id AND race_id=j.race_id AND stage_id=j.stage_id AND status='completed';
 IF s IS NULL OR s->'verification_only' IS DISTINCT FROM 'false'::jsonb THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 u:=s#>'{output_snapshot,universalResult}';
 FOREACH k IN ARRAY ARRAY['phase1Opening','phase2Development','phase3Decisive','phase4Finish'] LOOP
 v:=u#>ARRAY['roadRaceResolution',k];
 IF jsonb_typeof(v)='object' THEN
 scoped:='{}';
 FOR key IN SELECT unnest(ARRAY['successfulAttackRiderIds','breakawayRiderIds','breakawayRiderIdsAtEnd']) LOOP
 IF jsonb_typeof(v->key)='array' THEN scoped:=scoped||jsonb_build_object(key,(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(v->key) a WHERE EXISTS(SELECT 1 FROM jsonb_array_elements(rr) r WHERE r->>'rider_id'=a#>>'{}'))); END IF;
 END LOOP;
 FOR key IN SELECT unnest(ARRAY['attackAttempts','riderEnergy']) LOOP
 IF jsonb_typeof(v->key)='array' THEN scoped:=scoped||jsonb_build_object(key,(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(v->key) a WHERE a->>'teamId'=j.team_id::text)); END IF;
 END LOOP;
 phases:=phases||jsonb_build_object(k,scoped);
 END IF;
 END LOOP;
 scoped:=jsonb_build_object(
 'roadCommandResolution',jsonb_build_object('riders',(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(u#>'{roadCommandResolution,riders}')='array' THEN u#>'{roadCommandResolution,riders}' ELSE '[]' END) a WHERE a->>'teamId'=j.team_id::text)),
 'postStageUpdate',jsonb_build_object('riderUpdates',(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(u#>'{postStageUpdate,riderUpdates}')='array' THEN u#>'{postStageUpdate,riderUpdates}' ELSE '[]' END) a WHERE a->>'teamId'=j.team_id::text)),
 'phase9Modifiers',jsonb_build_object('teams',(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(u#>'{phase9Modifiers,teams}')='array' THEN u#>'{phase9Modifiers,teams}' ELSE '[]' END) a WHERE a->>'teamId'=j.team_id::text)),
 'riderSuitability',(SELECT coalesce(jsonb_agg(a),'[]') FROM jsonb_array_elements(CASE WHEN jsonb_typeof(u->'riderSuitability')='array' THEN u->'riderSuitability' ELSE '[]' END) a WHERE a->>'teamId'=j.team_id::text),
 'roadRaceResolution',phases);
 SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]') INTO inc FROM (SELECT team_id,rider_id,incident_type,incident_severity,km_marker,phase_number,terrain_type,time_loss_seconds,caused_dnf FROM public.race_stage_incidents WHERE race_id=j.race_id AND stage_id=j.stage_id AND simulation_run_id=j.simulation_run_id AND team_id=j.team_id) x;
 RETURN jsonb_build_object('status','ready','publication',p,'results',rr,'incidentRows',inc,'run',jsonb_build_object('id',j.simulation_run_id,'race_id',j.race_id,'stage_id',j.stage_id,'status','completed','result_summary_json',jsonb_build_object('verification_only',false,'engineKey',s->'engineKey','engineVersion',s->'engineVersion','output_snapshot',jsonb_build_object('universalResult',scoped))));
END $fn$;
CREATE OR REPLACE FUNCTION public.finish_stage_report_job_v1(p_job_id uuid,p_token uuid,p_report jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp; admission integer;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF p_token IS NULL OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN jsonb_build_object('status','busy_or_invalid'); END IF;
 SELECT * INTO j FROM public.race_stage_team_report_jobs WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','stale'); END IF;
 admission:=private.stage_report_demand_admission_v1(j.team_id,j.simulation_run_id);
 IF admission=0 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF j.expires_game_at<=game_now THEN
 UPDATE public.race_stage_team_report_jobs SET status='failed',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 RETURN jsonb_build_object('status','expired');
 END IF;
 IF p_report IS NULL THEN
 UPDATE public.race_stage_team_report_jobs SET attempts=attempts+1,status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,next_attempt_at=clock_timestamp()+interval '5 minutes',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 RETURN jsonb_build_object('status',CASE WHEN j.attempts+1>=3 THEN 'failed' ELSE 'retry' END);
 END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN
 UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,next_attempt_at=clock_timestamp()+interval '5 minutes' WHERE id=j.id;
 RETURN jsonb_build_object('status','deferred');
 END IF;
 IF jsonb_typeof(p_report) IS DISTINCT FROM 'object' OR p_report->>'teamId' IS DISTINCT FROM j.team_id::text OR p_report->>'reportVersion' IS DISTINCT FROM j.report_version::text OR octet_length(p_report::text)>262144 THEN RAISE EXCEPTION 'invalid report payload'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=j.team_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 OR NOT EXISTS(SELECT 1 FROM public.race_operations_stage_status_v1 p WHERE p.stage_id=j.stage_id AND p.race_id=j.race_id AND p.calculation_run_id=j.simulation_run_id AND p.results_published IS TRUE AND p.completion_status='done' AND p.calculation_status='done' AND p.is_cancelled IS FALSE)
 OR NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=j.stage_id AND s.race_id=j.race_id AND s.team_id=j.team_id AND s.simulation_run_id=j.simulation_run_id)
 OR EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=j.stage_id AND s.race_id=j.race_id AND s.simulation_run_id IS DISTINCT FROM j.simulation_run_id)
 THEN RETURN jsonb_build_object('status','ineligible'); END IF;
 INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
 VALUES(j.race_id,j.stage_id,j.team_id,j.simulation_run_id,j.report_version,p_report,j.expires_game_at)
 ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
 UPDATE public.race_stage_team_report_jobs SET status='completed',lease_token=NULL,lease_until=NULL WHERE id=j.id;
 UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+CASE WHEN admission=2 THEN interval '2 minutes' ELSE interval '5 seconds' END) WHERE singleton;
 RETURN jsonb_build_object('status','completed');
END $fn$;
CREATE OR REPLACE FUNCTION public.defer_stage_report_job_v1(p_job_id uuid,p_token uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
BEGIN
 IF p_token IS NULL THEN RETURN jsonb_build_object('status','stale'); END IF;
 UPDATE public.race_stage_team_report_jobs
 SET lease_token=NULL,lease_until=NULL,next_attempt_at=clock_timestamp()+interval '30 seconds'
 WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp();
 RETURN jsonb_build_object('status',CASE WHEN FOUND THEN 'deferred' ELSE 'stale' END);
END $fn$;
COMMIT;
