-- Review candidate only. No production execution.
BEGIN;
CREATE FUNCTION public.load_stage_report_evidence_v1(p_job_id uuid,p_token uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; s jsonb; u jsonb; p jsonb; rr jsonb; inc jsonb; phases jsonb:='{}'; k text; key text; v jsonb; scoped jsonb; game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF ppm_global_background_private.background_allowed() IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 SELECT * INTO j FROM public.race_stage_team_report_jobs WHERE id=p_job_id AND lease_token=p_token AND lease_until>clock_timestamp() AND status='pending' AND expires_game_at>game_now;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','unavailable'); END IF;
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
END $$;
REVOKE ALL ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid) TO service_role;
COMMIT;

