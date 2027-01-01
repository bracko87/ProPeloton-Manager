-- PRIVATE REVIEW ONLY. NOT AN AUTOMATIC MIGRATION. No scheduler/race engine writes.
-- New policy: always 3 coins for non-premium within 3 game days; premium free within 7.
-- Physical retention up to 7 days, independent of entitlement, to support upgrades.
-- Existing cached records retain their physical expiration; all access is rechecked.
BEGIN;
SET LOCAL lock_timeout='100ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id<>'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 THEN RAISE EXCEPTION 'LECO-only pilot required'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('private.stage_report_access_context_v2(uuid,uuid)')),'missing') <> '273cf2586408c823c6a2d0e326aa1838' THEN RAISE EXCEPTION 'Unexpected definition: private.stage_report_access_context_v2'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('public.get_my_stage_report_access_v2(uuid,uuid)')),'missing') <> '0dd1afdb8d96641841fb3259de1a960f' THEN RAISE EXCEPTION 'Unexpected definition: public.get_my_stage_report_access_v2'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('public.request_my_stage_report_v2(uuid,uuid,boolean)')),'missing') <> 'abf3d59c6cd0ad8faae12915d0d688f5' THEN RAISE EXCEPTION 'Unexpected definition: public.request_my_stage_report_v2'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('public.generate_lightweight_stage_report_v1(uuid,uuid,uuid)')),'missing') <> '8e8b636e2c4b9d89a799032bbbf8f4d6' THEN RAISE EXCEPTION 'Unexpected definition: public.generate_lightweight_stage_report_v1'; END IF;
END $guard$;
CREATE OR REPLACE FUNCTION private.stage_report_access_context_v2(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE uid uuid:=auth.uid(); a record; now_game timestamp; published timestamp; expiry timestamp; access_expiry timestamp; is_premium boolean; cost integer; cached boolean; job_status text;
BEGIN
 IF uid IS NULL OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=p_team_id AND c.owner_user_id=uid AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF private.stage_report_team_enabled_v2(p_team_id) IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT s.race_id,s.simulation_run_id,s.details,l.published_game_at INTO a
 FROM public.race_stage_automation_state s LEFT JOIN public.race_stage_report_publication_clock l ON l.stage_id=s.stage_id AND l.simulation_run_id=s.simulation_run_id AND l.race_id=s.race_id
 WHERE s.stage_id=p_stage_id AND s.last_status='published' AND s.last_published_at IS NOT NULL AND s.simulation_run_id IS NOT NULL
 AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 published:=a.published_game_at;
 IF published IS NULL THEN
  BEGIN published:=(a.details->>'official_results_reveal_game_at')::timestamp;
  EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN jsonb_build_object('status','unavailable'); END;
 END IF;
 now_game:=public._get_current_game_clock_ts(); expiry:=published+interval '7 days';
 is_premium:=public.user_has_premium_access_v1(uid) IS TRUE;
 access_expiry:=CASE WHEN is_premium THEN expiry ELSE published+interval '3 days' END;
 IF published IS NULL OR now_game IS NULL OR now_game<published OR now_game>=access_expiry THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=p_stage_id AND s.race_id=a.race_id AND s.team_id=p_team_id AND s.simulation_run_id=a.simulation_run_id) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 cost:=CASE WHEN is_premium OR EXISTS(
  SELECT 1 FROM private.stage_report_coin_unlock_v2 u WHERE u.user_id=uid AND u.stage_id=p_stage_id AND u.team_id=p_team_id AND u.simulation_run_id=a.simulation_run_id AND u.report_version=1 AND u.expires_game_at>now_game
 ) THEN 0 ELSE 3 END;
 SELECT EXISTS(SELECT 1 FROM public.race_stage_team_reports r WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=a.simulation_run_id AND r.race_id=a.race_id AND r.report_version=1 AND r.expires_game_at>now_game) INTO cached;
 SELECT j.status INTO job_status FROM public.race_stage_team_report_jobs j WHERE j.stage_id=p_stage_id AND j.team_id=p_team_id AND j.simulation_run_id=a.simulation_run_id AND j.report_version=1;
 RETURN jsonb_build_object('status',CASE WHEN cached THEN CASE WHEN cost=0 THEN 'ready' ELSE 'unlock' END WHEN job_status='pending' THEN 'pending' WHEN job_status IN ('failed','completed') THEN 'unavailable' ELSE 'generate' END,
 'raceId',a.race_id,'runId',a.simulation_run_id,'coinCost',cost,'expiresGameAt',access_expiry,'storageExpiresGameAt',expiry);
END $$;

CREATE OR REPLACE FUNCTION public.get_my_stage_report_access_v2(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb;
BEGIN
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 RETURN ctx-'raceId'-'runId'-'storageExpiresGameAt';
END $$;

CREATE OR REPLACE FUNCTION public.request_my_stage_report_v2(p_stage_id uuid,p_team_id uuid,p_confirm_coins boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb; uid uuid:=auth.uid(); race_id uuid; run_id uuid; expiry timestamp; storage_expiry timestamp; cost integer; payload jsonb; did_debit boolean; system_key text;
BEGIN
 IF uid IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('stage-report-request:'||coalesce(p_team_id::text,''),0)) THEN RETURN jsonb_build_object('status','busy'); END IF;
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 IF ctx->>'status' IN ('unavailable','pending') THEN RETURN ctx-'raceId'-'runId'-'storageExpiresGameAt'; END IF;
 race_id:=(ctx->>'raceId')::uuid;run_id:=(ctx->>'runId')::uuid;expiry:=(ctx->>'expiresGameAt')::timestamp;cost:=(ctx->>'coinCost')::integer;storage_expiry:=(ctx->>'storageExpiresGameAt')::timestamp;
 IF cost=3 AND NOT coalesce(p_confirm_coins,false) THEN RETURN jsonb_build_object('status','confirmation_required','coinCost',3,'expiresGameAt',expiry); END IF;
 IF ctx->>'status'='generate' THEN
  IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs j WHERE j.team_id=p_team_id AND j.status='pending' AND j.expires_game_at>public._get_current_game_clock_ts() OFFSET 2 LIMIT 1) THEN RETURN jsonb_build_object('status','busy'); END IF;
  INSERT INTO public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at)
  VALUES(race_id,p_stage_id,p_team_id,run_id,1,storage_expiry)
  ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
  RETURN jsonb_build_object('status','pending','coinCost',cost,'expiresGameAt',expiry);
 END IF;
 SELECT r.report_data INTO payload FROM public.race_stage_team_reports r
 WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=run_id AND r.report_version=1 AND r.expires_game_at>public._get_current_game_clock_ts();
 IF payload IS NULL OR payload->>'teamId' IS DISTINCT FROM p_team_id::text OR payload->>'reportVersion' IS DISTINCT FROM '1'
 OR jsonb_typeof(payload->'results') IS DISTINCT FROM 'array' THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF jsonb_array_length(payload->'results')=0 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF cost=3 THEN
  system_key:='stage_report_v2:'||p_stage_id::text||':'||p_team_id::text||':'||run_id::text;
  -- Same user/team/run is serialized by the request advisory lock; transactionally store the unlock.
  BEGIN
   did_debit:=public.debit_user_coins_idempotent_v1(uid,3,'stage_report_unlock',system_key,jsonb_build_object('stage_id',p_stage_id,'team_id',p_team_id,'simulation_run_id',run_id));
   IF did_debit IS DISTINCT FROM true THEN RETURN jsonb_build_object('status','payment_unavailable'); END IF;
   INSERT INTO private.stage_report_coin_unlock_v2(user_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at) VALUES(uid,p_stage_id,p_team_id,run_id,1,storage_expiry);
  EXCEPTION WHEN OTHERS THEN RETURN jsonb_build_object('status','payment_unavailable'); END;
 END IF;
 RETURN jsonb_build_object('status','ready','report',payload,'expiresGameAt',expiry,'coinCost',0);
END $$;

CREATE OR REPLACE FUNCTION public.generate_lightweight_stage_report_v1(p_stage_id uuid,p_team_id uuid,p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET lock_timeout='100ms' AS $fn$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp; published timestamp; access_expiry timestamp; storage_expiry timestamp;
 rr jsonb; rec jsonb; cmds jsonb; inc jsonb; result jsonb;
 rider_count integer; recovery_count integer; incident_count integer; engine text;
BEGIN
 IF p_team_id IS DISTINCT FROM 'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid
 OR p_user_id IS NULL
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id)
 OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id WHERE c.id=p_team_id AND c.owner_user_id=p_user_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 THEN RETURN jsonb_build_object('status','busy'); END IF;
 IF NOT private.stage_report_lightweight_capacity_v1() THEN RETURN jsonb_build_object('status','deferred'); END IF;
 -- Never steal a live lease. Expired legacy leases are recovered at most one at a time,
 -- with no report generated in that transaction and with the normal retry policy.
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL AND lease_until>clock_timestamp()) THEN RETURN jsonb_build_object('status','busy'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL) THEN
  UPDATE public.race_stage_team_report_jobs SET lease_token=NULL,lease_until=NULL,attempts=least(attempts+1,3),status=CASE WHEN attempts+1>=3 THEN 'failed' ELSE 'pending' END,next_attempt_at=clock_timestamp()+interval '5 minutes' WHERE lease_token IS NOT NULL AND lease_until<=clock_timestamp();
  UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
  RETURN jsonb_build_object('status','deferred');
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_click_gate_v1 WHERE singleton AND next_at<=clock_timestamp()) THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
 SELECT x.* INTO j FROM public.race_stage_team_report_jobs x
 JOIN public.race_stage_automation_state s ON s.stage_id=x.stage_id AND s.race_id=x.race_id AND s.simulation_run_id=x.simulation_run_id
 JOIN public.race_stages st ON st.id=x.stage_id AND st.race_id=x.race_id AND st.weather_cancelled IS FALSE
 LEFT JOIN public.race_operations_stage_status_v1 p ON p.stage_id=x.stage_id
 JOIN public.race_stage_authoritative_runs a ON a.stage_id=x.stage_id AND a.race_id=x.race_id AND a.simulation_run_id=x.simulation_run_id
 WHERE x.stage_id=p_stage_id AND x.team_id=p_team_id AND x.report_version=1 AND x.status='pending' AND x.attempts<3
 AND x.next_attempt_at<=clock_timestamp() AND x.expires_game_at>game_now
 AND s.last_status='published' AND s.last_published_at IS NOT NULL
 AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb
 AND (p.stage_id IS NULL OR (p.race_id=x.race_id AND p.calculation_run_id=x.simulation_run_id AND p.results_published IS TRUE AND p.results_published_at_real IS NOT NULL AND p.calculation_status='done' AND p.completion_status='done' AND p.is_cancelled IS FALSE))
 LIMIT 1 FOR UPDATE OF x SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','idle'); END IF;
 SELECT coalesce(l.published_game_at,(s.details->>'official_results_reveal_game_at')::timestamp) INTO published
 FROM public.race_stage_automation_state s LEFT JOIN public.race_stage_report_publication_clock l ON l.stage_id=s.stage_id AND l.race_id=s.race_id AND l.simulation_run_id=s.simulation_run_id
 WHERE s.stage_id=j.stage_id AND s.race_id=j.race_id AND s.simulation_run_id=j.simulation_run_id;
 storage_expiry:=published+interval '7 days';
 access_expiry:=CASE WHEN public.user_has_premium_access_v1(p_user_id) IS TRUE THEN storage_expiry ELSE published+interval '3 days' END;
 IF published IS NULL OR game_now<published OR game_now>=access_expiry THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_team_reports r WHERE r.stage_id=j.stage_id AND r.team_id=j.team_id AND r.simulation_run_id=j.simulation_run_id AND r.report_version=1) THEN
  UPDATE public.race_stage_team_report_jobs SET status='completed' WHERE id=j.id;
  RETURN jsonb_build_object('status','completed');
 END IF;
 SELECT r.engine_version INTO engine FROM public.race_stage_simulation_runs r WHERE r.id=j.simulation_run_id AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.status='completed';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF (SELECT count(*) FROM (SELECT 1 FROM public.race_stage_results r WHERE r.stage_id=j.stage_id LIMIT 513) bounded)>512 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF EXISTS(SELECT 1 FROM public.race_stage_results r WHERE r.stage_id=j.stage_id AND r.race_id=j.race_id AND r.simulation_run_id IS DISTINCT FROM j.simulation_run_id) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 -- The 17th rider / 65th incident means an oversized source, never silently truncated.
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.rank NULLS LAST,x.rider_id),'[]'::jsonb),count(*) INTO rr,rider_count
 FROM (SELECT r.rider_id,r.rider_name_snapshot,r.rank,r.status,r.elapsed_seconds,r.gap_seconds,r.finish_points,r.sprint_points,r.mountain_points
 FROM public.race_stage_results r WHERE r.simulation_run_id=j.simulation_run_id AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.team_id=j.team_id LIMIT 17) x;
 IF rider_count<1 OR rider_count>16 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('riderId',s.rider_id,'startEnergy',s.start_stamina,'finishEnergy',s.finish_stamina,'fatigueBefore',s.fatigue_before_stage,'fatigueAfterStage',s.fatigue_after_stage,'appliedFatigueGain',s.fatigue_gain) ORDER BY s.rider_id),'[]'::jsonb),
 coalesce(jsonb_agg(jsonb_build_object('riderId',s.rider_id,'stageRole',s.role_code,'phases','[]'::jsonb) ORDER BY s.rider_id),'[]'::jsonb),count(*)
 INTO rec,cmds,recovery_count
 FROM jsonb_array_elements(rr) x
 CROSS JOIN LATERAL (SELECT r.rider_id,r.start_stamina,r.finish_stamina,r.fatigue_before_stage,r.fatigue_after_stage,r.fatigue_gain,r.role_code FROM public.race_stage_rider_states r WHERE r.simulation_run_id=j.simulation_run_id AND r.rider_id=(x->>'rider_id')::uuid AND r.race_id=j.race_id AND r.stage_id=j.stage_id AND r.team_id=j.team_id AND r.start_stamina IS NOT NULL AND r.finish_stamina IS NOT NULL LIMIT 1) s;
 -- Do not produce or charge for a result-only report if the recovery evidence is absent.
 IF recovery_count=0 OR recovery_count>rider_count THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.km_marker NULLS LAST,x.rider_id),'[]'::jsonb),count(*) INTO inc,incident_count
 FROM (SELECT i.rider_id,i.incident_type,i.incident_severity,i.km_marker,i.phase_number,i.terrain_type,i.time_loss_seconds,i.caused_dnf
 FROM public.race_stage_incidents i WHERE i.simulation_run_id=j.simulation_run_id AND i.race_id=j.race_id AND i.stage_id=j.stage_id AND i.team_id=j.team_id AND EXISTS(SELECT 1 FROM jsonb_array_elements(rr) r WHERE r->>'rider_id'=i.rider_id::text) LIMIT 65) x;
 IF incident_count>64 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 result:=jsonb_build_object('reportVersion',1,'teamId',j.team_id,'evidenceSource','official_stage_rows_v1','engine',jsonb_build_object('engineVersion',engine),
 'coverage',jsonb_build_object('participants',rider_count,'recovery',recovery_count,'commands',0,'resources',0),
 'results',rr,'recovery',rec,'commands',cmds,'incidents',inc,'incidentEvidenceAvailable',true,
 'tactics','[]'::jsonb,'energy','[]'::jsonb,'objectives','[]'::jsonb,'resources','[]'::jsonb,'suitability','[]'::jsonb,'recommendations','[]'::jsonb);
 IF octet_length(result::text)>65536 THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 -- Recheck pressure, exact official scope, expiry before a tiny cache write.
 IF NOT private.stage_report_lightweight_capacity_v1() OR public._get_current_game_clock_ts() IS NULL OR public._get_current_game_clock_ts()>=least(j.expires_game_at,access_expiry) THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stages st WHERE st.id=j.stage_id AND st.race_id=j.race_id AND st.weather_cancelled IS FALSE) OR NOT EXISTS(SELECT 1 FROM public.race_stage_automation_state s JOIN public.race_stage_authoritative_runs a ON a.stage_id=s.stage_id AND a.simulation_run_id=s.simulation_run_id WHERE s.stage_id=j.stage_id AND s.simulation_run_id=j.simulation_run_id AND s.race_id=j.race_id AND a.race_id=j.race_id AND s.last_status='published' AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
 VALUES(j.race_id,j.stage_id,j.team_id,j.simulation_run_id,1,result,least(j.expires_game_at,storage_expiry)) ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
 UPDATE public.race_stage_team_report_jobs SET status='completed' WHERE id=j.id;
 UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
 IF NOT FOUND THEN RAISE EXCEPTION 'report cooldown gate missing'; END IF;
 RETURN jsonb_build_object('status','completed');
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN jsonb_build_object('status','unavailable');
WHEN lock_not_available THEN RETURN jsonb_build_object('status','deferred');
END $fn$;
COMMIT;
