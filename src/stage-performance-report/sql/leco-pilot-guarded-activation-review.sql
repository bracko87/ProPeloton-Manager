-- PRIVATE HOLD: exact tested activation transaction. Not an automatic migration. Do not remove guards.
BEGIN;
SET LOCAL lock_timeout='150ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR ppm_global_background_private.background_allowed() IS DISTINCT FROM true
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 OR (SELECT count(*) FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending')>20
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp() AND (jobid=173 OR (jobid IN(24,153,158,370,151) AND scheduled_at+make_interval(mins=>CASE WHEN jobid=24 THEN 10 WHEN jobid IN(153,158) THEN 30 ELSE 60 END)<=clock_timestamp())))
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE last_attempt_at>clock_timestamp()-interval '5 seconds')
 OR EXISTS(SELECT 1 FROM pg_stat_activity WHERE wait_event_type='Lock' AND pid<>pg_backend_pid())
 THEN RAISE EXCEPTION 'report pilot safety gate closed; no changes'; END IF;
 IF to_regprocedure('public.get_my_stage_report_access_v2(uuid,uuid)') IS NOT NULL
 OR to_regclass('public.race_stage_team_reports') IS NOT NULL
 OR to_regclass('public.race_stage_team_report_jobs') IS NOT NULL
 THEN RAISE EXCEPTION 'report pilot already or partially installed; no changes'; END IF;
 IF (SELECT count(*) FROM private.stage_report_pilot_v1)<>1
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_v1 p JOIN public.clubs c ON c.id=p.team_id JOIN auth.users u ON u.id=c.owner_user_id WHERE c.name='LECO Cycling Team' AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 THEN RAISE EXCEPTION 'unexpected pilot scope; no changes'; END IF;
END $guard$;

-- Review candidate only. Do not apply to production before approval.

CREATE TABLE public.race_stage_team_reports (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 race_id uuid NOT NULL,
 stage_id uuid NOT NULL,
 team_id uuid NOT NULL REFERENCES public.clubs(id),
 simulation_run_id uuid NOT NULL REFERENCES public.race_stage_simulation_runs(id),
 report_version integer NOT NULL CHECK (report_version > 0),
 report_data jsonb NOT NULL CHECK (jsonb_typeof(report_data) = 'object'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(stage_id,team_id,simulation_run_id,report_version),
 CHECK (report_data ? 'teamId' AND report_data->>'teamId' = team_id::text),
 CHECK (report_data ? 'reportVersion' AND report_data->>'reportVersion' = report_version::text)
);
ALTER TABLE public.race_stage_team_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_team_reports FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.race_stage_team_reports TO service_role;


-- Review candidate only; apply after storage-review.sql in isolated database.

CREATE TABLE public.race_stage_team_report_jobs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 race_id uuid NOT NULL,
 stage_id uuid NOT NULL,
 team_id uuid NOT NULL REFERENCES public.clubs(id),
 simulation_run_id uuid NOT NULL REFERENCES public.race_stage_simulation_runs(id),
 report_version integer NOT NULL CHECK(report_version > 0),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','completed','failed')),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 3),
 next_attempt_at timestamptz NOT NULL DEFAULT now(),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(stage_id,team_id,simulation_run_id,report_version),
 CHECK(status <> 'pending' OR attempts < 3)
);
CREATE INDEX race_stage_team_report_jobs_pending_idx ON public.race_stage_team_report_jobs(next_attempt_at,id) WHERE status='pending';
ALTER TABLE public.race_stage_team_report_jobs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_team_report_jobs FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.race_stage_team_report_jobs TO service_role;


-- Review candidate only. Apply to empty report tables before enabling workers.

ALTER TABLE public.race_stage_team_reports ADD COLUMN expires_game_at timestamp without time zone NOT NULL;
ALTER TABLE public.race_stage_team_report_jobs ADD COLUMN expires_game_at timestamp without time zone NOT NULL;
CREATE INDEX race_stage_team_reports_expiry_idx ON public.race_stage_team_reports(expires_game_at,id);
CREATE INDEX race_stage_team_report_jobs_expiry_idx ON public.race_stage_team_report_jobs(expires_game_at,id);
-- Internal cleanup statements must run in one transaction under the same worker
-- advisory lock, with the authoritative game timestamp bound as $1.
-- No race source table is modified.


-- Review candidate only; not a production migration.
-- Apply after retention-review.sql to empty report job tables.

ALTER TABLE public.race_stage_team_report_jobs
 ADD COLUMN lease_token uuid,
 ADD COLUMN lease_until timestamptz,
 ADD CONSTRAINT report_job_lease_pair CHECK ((lease_token IS NULL) = (lease_until IS NULL)),
 ADD CONSTRAINT report_job_lease_pending CHECK (lease_token IS NULL OR status='pending');
-- Enforce one leased job globally, including expired leases until recovered.
CREATE UNIQUE INDEX report_job_single_lease_idx
 ON public.race_stage_team_report_jobs ((true)) WHERE lease_token IS NOT NULL;
CREATE INDEX report_job_lease_expiry_idx
 ON public.race_stage_team_report_jobs (lease_until) WHERE lease_token IS NOT NULL;


-- Review candidate only; requires retention and lease candidates.

CREATE FUNCTION public.finish_stage_report_job_v1(p_job_id uuid,p_token uuid,p_report jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('ppm_global_background_sql_lane_v1',0))
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time())
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 IF p_token IS NULL OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) THEN RETURN jsonb_build_object('status','busy_or_invalid'); END IF;
 SELECT * INTO j FROM public.race_stage_team_report_jobs WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp() FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','stale'); END IF;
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
 RETURN jsonb_build_object('status','completed');
END $$;
REVOKE ALL ON FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) TO service_role;


-- Private review only. Never count optimization/race deferrals as failures.

CREATE FUNCTION public.defer_stage_report_job_v1(p_job_id uuid,p_token uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF p_token IS NULL THEN RETURN jsonb_build_object('status','stale'); END IF;
 UPDATE public.race_stage_team_report_jobs
 SET lease_token=NULL,lease_until=NULL,next_attempt_at=clock_timestamp()+interval '5 minutes'
 WHERE id=p_job_id AND status='pending' AND lease_token=p_token AND lease_until>clock_timestamp();
 RETURN jsonb_build_object('status',CASE WHEN FOUND THEN 'deferred' ELSE 'stale' END);
END $$;
REVOKE ALL ON FUNCTION public.defer_stage_report_job_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.defer_stage_report_job_v1(uuid,uuid) TO service_role;


-- Review candidate only. No production execution.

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


-- Review candidate only. No trigger or production wiring.

CREATE TABLE public.race_stage_report_publication_clock (
 stage_id uuid NOT NULL,
 race_id uuid NOT NULL,
 simulation_run_id uuid NOT NULL,
 published_game_at timestamp without time zone NOT NULL,
 published_real_at timestamptz NOT NULL,
 PRIMARY KEY(stage_id,simulation_run_id)
);
ALTER TABLE public.race_stage_report_publication_clock ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_report_publication_clock FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT ON public.race_stage_report_publication_clock TO service_role;
CREATE FUNCTION public.capture_stage_report_publication_clock_v1(p_stage_id uuid,p_race_id uuid,p_run_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE game_now timestamp;
BEGIN
 -- Call only within the authoritative successful publication transaction.
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN false; END IF;
 INSERT INTO public.race_stage_report_publication_clock(stage_id,race_id,simulation_run_id,published_game_at,published_real_at)
 VALUES(p_stage_id,p_race_id,p_run_id,game_now,clock_timestamp())
 ON CONFLICT(stage_id,simulation_run_id) DO NOTHING;
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.capture_stage_report_publication_clock_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.capture_stage_report_publication_clock_v1(uuid,uuid,uuid) TO service_role;


-- PRIVATE REVIEW: on-demand access only. Requires report storage, jobs, retention,
-- publication clock, ownership and existing coin wallet infrastructure. No production activation.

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


-- Private review only. No scheduler wiring or race-source writes.

CREATE TABLE private.stage_report_click_gate_v1 (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 next_at timestamptz NOT NULL DEFAULT '-infinity'
);
INSERT INTO private.stage_report_click_gate_v1 DEFAULT VALUES;
ALTER TABLE private.stage_report_click_gate_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_click_gate_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.claim_clicked_stage_report_v1(p_stage_id uuid,p_team_id uuid,p_user_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE j public.race_stage_team_report_jobs%ROWTYPE; game_now timestamp;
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
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND ready_at<=clock_timestamp())
 -- block_critical persists after optional cooldown; next_at and pending_buffer are authoritative.
 OR NOT EXISTS(SELECT 1 FROM ppm_global_background_private.gate WHERE singleton AND pending_buffer=0 AND next_at<=clock_timestamp() AND server_started_at=pg_postmaster_start_time() )
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.requests WHERE status='pending')
 THEN RETURN jsonb_build_object('status','deferred'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','deferred'); END IF;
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
 UPDATE private.stage_report_click_gate_v1 SET next_at=clock_timestamp()+interval '2 minutes'
 WHERE singleton AND next_at<=clock_timestamp();
 IF NOT FOUND THEN RETURN jsonb_build_object('status','deferred'); END IF;
 -- Bounded cleanup only during an admitted click, never on a timer.
 DELETE FROM public.race_stage_team_reports WHERE id IN (SELECT id FROM public.race_stage_team_reports WHERE expires_game_at<=game_now ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM public.race_stage_team_report_jobs WHERE id IN (SELECT id FROM public.race_stage_team_report_jobs WHERE expires_game_at<=game_now AND lease_token IS NULL ORDER BY expires_game_at,id LIMIT 10 FOR UPDATE SKIP LOCKED);
 DELETE FROM private.stage_report_coin_unlock_v2 WHERE (user_id,stage_id,team_id,simulation_run_id,report_version) IN (SELECT user_id,stage_id,team_id,simulation_run_id,report_version FROM private.stage_report_coin_unlock_v2 WHERE expires_game_at<=game_now ORDER BY expires_game_at LIMIT 10 FOR UPDATE SKIP LOCKED);
 UPDATE public.race_stage_team_report_jobs SET lease_token=gen_random_uuid(),lease_until=clock_timestamp()+interval '60 seconds'
 WHERE id=j.id RETURNING * INTO j;
 RETURN jsonb_build_object('status','claimed','job',to_jsonb(j));
END $$;
REVOKE ALL ON FUNCTION public.claim_clicked_stage_report_v1(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_clicked_stage_report_v1(uuid,uuid,uuid) TO service_role;
-- Trusted server worker only; token and job-scope checks remain inside both functions.
ALTER FUNCTION public.load_stage_report_evidence_v1(uuid,uuid) SECURITY DEFINER;
ALTER FUNCTION public.finish_stage_report_job_v1(uuid,uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.defer_stage_report_job_v1(uuid,uuid) SECURITY DEFINER;
REVOKE ALL ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid),public.finish_stage_report_job_v1(uuid,uuid,jsonb),public.defer_stage_report_job_v1(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.load_stage_report_evidence_v1(uuid,uuid),public.finish_stage_report_job_v1(uuid,uuid,jsonb),public.defer_stage_report_job_v1(uuid,uuid) TO service_role;


-- Private review only. Preserve the existing pilot without regenerating or deleting it.

-- The existing explicitly approved cache pilot is the only initial rollout scope.
INSERT INTO private.stage_report_pilot_teams_v2(team_id)
SELECT DISTINCT team_id FROM private.stage_report_pilot_v1
ON CONFLICT DO NOTHING;
INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
SELECT p.race_id,p.stage_id,p.team_id,p.simulation_run_id,1,p.report_data,
 LEAST(p.expires_game_at,(a.details->>'official_results_reveal_game_at')::timestamp+interval '10 days')
FROM private.stage_report_pilot_v1 p
JOIN public.race_stage_automation_state a ON a.stage_id=p.stage_id AND a.race_id=p.race_id AND a.simulation_run_id=p.simulation_run_id
WHERE a.last_status='published' AND a.last_published_at IS NOT NULL
AND a.details->'results_published'='true'::jsonb AND a.details->'official_outputs_persisted'='true'::jsonb
AND a.details->'publication_pending'='false'::jsonb
AND LEAST(p.expires_game_at,(a.details->>'official_results_reveal_game_at')::timestamp+interval '10 days')>public._get_current_game_clock_ts()
ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;

DO $verify$
BEGIN
 IF (SELECT count(*) FROM private.stage_report_pilot_teams_v2)<>1
 OR EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE allow_all)
 OR EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs)
 OR (SELECT count(*) FROM public.race_stage_team_reports)>1
 THEN RAISE EXCEPTION 'unexpected activation scope; rollback'; END IF;
END $verify$;
COMMIT;