-- PRIVATE REVIEW: on-demand access only. Requires report storage, jobs, retention,
-- publication clock, ownership and existing coin wallet infrastructure. No production activation.
BEGIN;
-- Default is closed to every team. Adopt only specifically approved pilot teams.
CREATE TABLE private.stage_report_rollout_v2(singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),allow_all boolean NOT NULL DEFAULT false);
INSERT INTO private.stage_report_rollout_v2 DEFAULT VALUES;
CREATE TABLE private.stage_report_pilot_teams_v2(team_id uuid PRIMARY KEY);
ALTER TABLE private.stage_report_rollout_v2 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.stage_report_pilot_teams_v2 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_rollout_v2,private.stage_report_pilot_teams_v2 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.stage_report_team_enabled_v2(p_team_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id)
$$;
REVOKE ALL ON FUNCTION private.stage_report_team_enabled_v2(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE private.stage_report_coin_unlock_v2 (
 user_id uuid NOT NULL,stage_id uuid NOT NULL,team_id uuid NOT NULL,simulation_run_id uuid NOT NULL,
 report_version integer NOT NULL CHECK(report_version=1),expires_game_at timestamp NOT NULL,
 PRIMARY KEY(user_id,stage_id,team_id,simulation_run_id,report_version)
);
CREATE INDEX stage_report_coin_unlock_expiry_v2_idx ON private.stage_report_coin_unlock_v2(expires_game_at);
CREATE INDEX stage_report_pending_team_v2_idx ON public.race_stage_team_report_jobs(team_id,expires_game_at) WHERE status='pending';
ALTER TABLE private.stage_report_coin_unlock_v2 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_coin_unlock_v2 FROM PUBLIC,anon,authenticated,service_role;

-- Scope and price are server-derived. Prefer captured publication time; use the existing
-- official game reveal timestamp for already-published stages lacking a capture.
CREATE FUNCTION private.stage_report_access_context_v2(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE uid uuid:=auth.uid(); a record; now_game timestamp; published timestamp; expiry timestamp; cost integer; cached boolean; job_status text;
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
 now_game:=public._get_current_game_clock_ts(); expiry:=published+interval '10 days';
 IF published IS NULL OR now_game IS NULL OR now_game<published OR now_game>=expiry THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_results s WHERE s.stage_id=p_stage_id AND s.race_id=a.race_id AND s.team_id=p_team_id AND s.simulation_run_id=a.simulation_run_id) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 cost:=CASE WHEN now_game<published+interval '3 days' OR public.user_has_premium_access_v1(uid) IS TRUE OR EXISTS(
  SELECT 1 FROM private.stage_report_coin_unlock_v2 u WHERE u.user_id=uid AND u.stage_id=p_stage_id AND u.team_id=p_team_id AND u.simulation_run_id=a.simulation_run_id AND u.report_version=1 AND u.expires_game_at>now_game
 ) THEN 0 ELSE 3 END;
 SELECT EXISTS(SELECT 1 FROM public.race_stage_team_reports r WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=a.simulation_run_id AND r.race_id=a.race_id AND r.report_version=1 AND r.expires_game_at>now_game) INTO cached;
 SELECT j.status INTO job_status FROM public.race_stage_team_report_jobs j WHERE j.stage_id=p_stage_id AND j.team_id=p_team_id AND j.simulation_run_id=a.simulation_run_id AND j.report_version=1;
 RETURN jsonb_build_object('status',CASE WHEN cached THEN CASE WHEN cost=0 THEN 'ready' ELSE 'unlock' END WHEN job_status='pending' THEN 'pending' WHEN job_status IN ('failed','completed') THEN 'unavailable' ELSE 'generate' END,
 'raceId',a.race_id,'runId',a.simulation_run_id,'coinCost',cost,'expiresGameAt',expiry);
END $$;
REVOKE ALL ON FUNCTION private.stage_report_access_context_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.get_my_stage_report_access_v2(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb;
BEGIN
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 RETURN ctx-'raceId'-'runId';
END $$;
REVOKE ALL ON FUNCTION public.get_my_stage_report_access_v2(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_stage_report_access_v2(uuid,uuid) TO authenticated;

-- One explicit click enqueues at most one team/stage/run. Never reads the engine snapshot.
-- Only debit on confirmed access to a successfully stored report, never on a pending or failed job.
CREATE FUNCTION public.request_my_stage_report_v2(p_stage_id uuid,p_team_id uuid,p_confirm_coins boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb; uid uuid:=auth.uid(); race_id uuid; run_id uuid; expiry timestamp; cost integer; payload jsonb; did_debit boolean; system_key text;
BEGIN
 IF uid IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('stage-report-request:'||coalesce(p_team_id::text,''),0)) THEN RETURN jsonb_build_object('status','busy'); END IF;
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 IF ctx->>'status' IN ('unavailable','pending') THEN RETURN ctx-'raceId'-'runId'; END IF;
 race_id:=(ctx->>'raceId')::uuid;run_id:=(ctx->>'runId')::uuid;expiry:=(ctx->>'expiresGameAt')::timestamp;cost:=(ctx->>'coinCost')::integer;
 IF cost=3 AND NOT coalesce(p_confirm_coins,false) THEN RETURN jsonb_build_object('status','confirmation_required','coinCost',3,'expiresGameAt',expiry); END IF;
 IF ctx->>'status'='generate' THEN
  IF EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs j WHERE j.team_id=p_team_id AND j.status='pending' AND j.expires_game_at>public._get_current_game_clock_ts() OFFSET 2 LIMIT 1) THEN RETURN jsonb_build_object('status','busy'); END IF;
  INSERT INTO public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at)
  VALUES(race_id,p_stage_id,p_team_id,run_id,1,expiry)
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
   INSERT INTO private.stage_report_coin_unlock_v2(user_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at) VALUES(uid,p_stage_id,p_team_id,run_id,1,expiry);
  EXCEPTION WHEN OTHERS THEN RETURN jsonb_build_object('status','payment_unavailable'); END;
 END IF;
 RETURN jsonb_build_object('status','ready','report',payload,'expiresGameAt',expiry,'coinCost',0);
END $$;
REVOKE ALL ON FUNCTION public.request_my_stage_report_v2(uuid,uuid,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.request_my_stage_report_v2(uuid,uuid,boolean) TO authenticated;

-- Retire the pilot reader only at full approved activation. Older clients may read an already
-- accessible report, never enqueue or debit, and may not bypass the three/ten-day gates.
CREATE OR REPLACE FUNCTION public.read_my_stage_report_v1(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb; data jsonb;
BEGIN
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 IF ctx->>'status' IS DISTINCT FROM 'ready' THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT r.report_data INTO data FROM public.race_stage_team_reports r WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=(ctx->>'runId')::uuid AND r.report_version=1 AND r.expires_game_at>public._get_current_game_clock_ts();
 RETURN CASE WHEN data IS NULL THEN jsonb_build_object('status','unavailable') ELSE jsonb_build_object('status','ready','report',data,'expiresGameAt',ctx->>'expiresGameAt') END;
END $$;
REVOKE ALL ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) TO authenticated;
COMMIT;

