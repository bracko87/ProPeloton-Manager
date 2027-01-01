-- PRIVATE LECO REVIEW ONLY; apply after access-policy-3-7-review.sql in the approved pilot.
-- No simulation, scheduler, public table, API permissions or scheduled work changes.
BEGIN;
SET LOCAL lock_timeout='100ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id<>'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 THEN RAISE EXCEPTION 'LECO-only pilot required'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('public.request_my_stage_report_v2(uuid,uuid,boolean)')),'missing') <> 'a1952cdb8ae5ee222b865e94fd37b596' THEN RAISE EXCEPTION 'Unexpected definition: public.request_my_stage_report_v2'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('public.read_my_stage_report_v1(uuid,uuid)')),'missing') <> 'ce108d843026677ac8930c461b0f51ff' THEN RAISE EXCEPTION 'Unexpected definition: public.read_my_stage_report_v1'; END IF;
END $guard$;
CREATE TABLE private.stage_report_compact_sections_v1(
 stage_id uuid NOT NULL, team_id uuid NOT NULL, simulation_run_id uuid NOT NULL,
 sections jsonb NOT NULL CHECK(octet_length(sections::text)<=65536),
 expires_game_at timestamp NOT NULL,
 PRIMARY KEY(stage_id,team_id,simulation_run_id)
);
CREATE INDEX stage_report_compact_sections_expiry_idx ON private.stage_report_compact_sections_v1(expires_game_at,stage_id,team_id,simulation_run_id);
ALTER TABLE private.stage_report_compact_sections_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_compact_sections_v1 FROM PUBLIC,anon,authenticated,service_role;

-- Trusted operator may prepare evidence from an already-exported official snapshot
-- or previously verified official detailed report. Never client supplied.
-- Import only a stage already requested, with exact official roster/run and a bounded payload.
CREATE FUNCTION private.adopt_stage_report_compact_sections_v1(p_stage_id uuid,p_team_id uuid,p_run_id uuid,p_sections jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $fn$
DECLARE st record; pub timestamp; game_now timestamp; roster jsonb; k text; lim integer; row_data jsonb;
BEGIN
 IF p_team_id IS DISTINCT FROM 'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id)
 OR p_sections IS NULL OR octet_length(p_sections::text)>65536
 OR p_sections->>'version' IS DISTINCT FROM '1'
 OR p_sections->>'stageId' IS DISTINCT FROM p_stage_id::text OR p_sections->>'teamId' IS DISTINCT FROM p_team_id::text OR p_sections->>'runId' IS DISTINCT FROM p_run_id::text
 OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 OR NOT private.stage_report_lightweight_capacity_v1()
 OR EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL AND lease_until>clock_timestamp())
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_click_gate_v1 WHERE singleton AND next_at<=clock_timestamp())
 THEN RETURN false; END IF;
 SELECT s.race_id,s.details,l.published_game_at INTO st
 FROM public.race_stage_automation_state s
 JOIN public.race_stage_authoritative_runs a ON a.stage_id=s.stage_id AND a.race_id=s.race_id AND a.simulation_run_id=s.simulation_run_id
 LEFT JOIN public.race_stage_report_publication_clock l ON l.stage_id=s.stage_id AND l.race_id=s.race_id AND l.simulation_run_id=s.simulation_run_id
 WHERE s.stage_id=p_stage_id AND s.simulation_run_id=p_run_id AND s.last_status='published' AND s.last_published_at IS NOT NULL
 AND s.details->'results_published'='true'::jsonb AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb;
 IF NOT FOUND THEN RETURN false; END IF;
 pub:=coalesce(st.published_game_at,(st.details->>'official_results_reveal_game_at')::timestamp);
 game_now:=public._get_current_game_clock_ts();
 IF pub IS NULL OR game_now IS NULL OR game_now<pub OR game_now>=pub+interval '7 days' THEN RETURN false; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs j WHERE j.stage_id=p_stage_id AND j.team_id=p_team_id AND j.simulation_run_id=p_run_id AND j.report_version=1 AND j.status IN ('pending','completed'))
 AND NOT EXISTS(SELECT 1 FROM public.race_stage_team_reports r WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=p_run_id AND r.report_version=1)
 THEN RETURN false; END IF;
 SELECT jsonb_agg(x.rider_id::text ORDER BY x.rider_id::text) INTO roster
 FROM (SELECT r.rider_id FROM public.race_stage_results r WHERE r.simulation_run_id=p_run_id AND r.stage_id=p_stage_id AND r.race_id=st.race_id AND r.team_id=p_team_id LIMIT 17)x;
 IF roster IS NULL OR jsonb_array_length(roster)>16 OR roster IS DISTINCT FROM p_sections->'participantIds' THEN RETURN false; END IF;
 FOR k,lim IN SELECT * FROM (VALUES ('commands',16),('tactics',64),('energy',64),('objectives',64),('recovery',16),('resources',1),('suitability',16),('recommendations',64))v LOOP
  IF jsonb_typeof(p_sections->k) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  IF jsonb_array_length(p_sections->k)>lim THEN RETURN false; END IF;
  FOR row_data IN SELECT value FROM jsonb_array_elements(p_sections->k) LOOP
   IF jsonb_typeof(row_data) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
   IF k<>'resources' AND NOT (k='recommendations' AND row_data->>'riderId' IS NULL) AND NOT coalesce(roster ? (row_data->>'riderId'),false) THEN RETURN false; END IF;
   IF k='commands' THEN
    IF jsonb_typeof(row_data->'phases') IS DISTINCT FROM 'array' THEN RETURN false; END IF;
    IF jsonb_array_length(row_data->'phases')>4 THEN RETURN false; END IF;
   END IF;
  END LOOP;
 END LOOP;
 IF jsonb_array_length(p_sections->'tactics')=0 AND jsonb_array_length(p_sections->'resources')=0 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_sections->'recovery') r WHERE r->>'estimatedDaysToFullRecovery' IS NOT NULL) THEN RETURN false; END IF;
 INSERT INTO private.stage_report_compact_sections_v1(stage_id,team_id,simulation_run_id,sections,expires_game_at)
 VALUES(p_stage_id,p_team_id,p_run_id,p_sections,pub+interval '7 days')
 ON CONFLICT(stage_id,team_id,simulation_run_id) DO NOTHING;
 IF NOT FOUND THEN RETURN false; END IF;
 -- Reclaim at most five expired compact rows only during an admitted import.
 DELETE FROM private.stage_report_compact_sections_v1 WHERE (stage_id,team_id,simulation_run_id) IN
 (SELECT stage_id,team_id,simulation_run_id FROM private.stage_report_compact_sections_v1 WHERE expires_game_at<=game_now ORDER BY expires_game_at,stage_id,team_id,simulation_run_id LIMIT 5 FOR UPDATE SKIP LOCKED);
 UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
 RETURN true;
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow OR lock_not_available THEN RETURN false;
END $fn$;
REVOKE ALL ON FUNCTION private.adopt_stage_report_compact_sections_v1(uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- One indexed lookup only for a lightweight report that has already passed
-- the ownership/participation/access/coin gate. No heavy generation on read.
CREATE FUNCTION private.stage_report_with_compact_sections_v1(p_stage_id uuid,p_team_id uuid,p_run_id uuid,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $fn$
DECLARE d jsonb; roster jsonb; k text; merged jsonb; d_commands jsonb; d_recovery jsonb;
BEGIN
 IF p_payload->>'evidenceSource' IS DISTINCT FROM 'official_stage_rows_v1' THEN RETURN p_payload; END IF;
 SELECT sections INTO d FROM private.stage_report_compact_sections_v1 WHERE stage_id=p_stage_id AND team_id=p_team_id AND simulation_run_id=p_run_id AND expires_game_at>public._get_current_game_clock_ts();
 IF d IS NULL THEN RETURN p_payload; END IF;
 SELECT jsonb_agg(r->>'rider_id' ORDER BY r->>'rider_id') INTO roster FROM jsonb_array_elements(p_payload->'results') r;
 IF roster IS DISTINCT FROM d->'participantIds' THEN RETURN p_payload; END IF;
 merged:=p_payload;
 FOR k IN SELECT unnest(ARRAY['tactics','energy','objectives','resources','suitability','recommendations']) LOOP
  merged:=jsonb_set(merged,ARRAY[k],d->k);
 END LOOP;
 -- Keep official row recovery and roles; enrich only recorded estimates and phase commands.
 IF jsonb_array_length(d->'commands')>0 THEN
  SELECT jsonb_agg(coalesce((SELECT x FROM jsonb_array_elements(d->'commands') x WHERE x->>'riderId'=r->>'riderId' LIMIT 1),r)) INTO d_commands FROM jsonb_array_elements(p_payload->'commands') r;
  merged:=jsonb_set(merged,'{commands}',coalesce(d_commands,'[]'::jsonb));
 END IF;
 SELECT jsonb_agg(CASE WHEN x->>'estimatedDaysToFullRecovery' IS NULL THEN r ELSE r||jsonb_build_object('estimatedDaysToFullRecovery',x->'estimatedDaysToFullRecovery') END) INTO d_recovery
 FROM jsonb_array_elements(p_payload->'recovery') r LEFT JOIN LATERAL (SELECT v AS x FROM jsonb_array_elements(d->'recovery') v WHERE v->>'riderId'=r->>'riderId' LIMIT 1) q ON true;
 merged:=jsonb_set(merged,'{recovery}',coalesce(d_recovery,'[]'::jsonb));
 merged:=merged||jsonb_build_object('evidenceSource','compact_recorded_sections_v1','coverage',p_payload->'coverage'||jsonb_build_object('commands',jsonb_array_length(d->'commands'),'resources',jsonb_array_length(d->'resources')));
 IF octet_length(merged::text)>65536 THEN RETURN p_payload; END IF;
 RETURN merged;
END $fn$;
REVOKE ALL ON FUNCTION private.stage_report_with_compact_sections_v1(uuid,uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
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
 payload:=private.stage_report_with_compact_sections_v1(p_stage_id,p_team_id,run_id,payload);
 RETURN jsonb_build_object('status','ready','report',payload,'expiresGameAt',expiry,'coinCost',0);
END $$;
CREATE OR REPLACE FUNCTION public.read_my_stage_report_v1(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE ctx jsonb; data jsonb;
BEGIN
 ctx:=private.stage_report_access_context_v2(p_stage_id,p_team_id);
 IF ctx->>'status' IS DISTINCT FROM 'ready' THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT r.report_data INTO data FROM public.race_stage_team_reports r WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.simulation_run_id=(ctx->>'runId')::uuid AND r.report_version=1 AND r.expires_game_at>public._get_current_game_clock_ts();
 data:=private.stage_report_with_compact_sections_v1(p_stage_id,p_team_id,(ctx->>'runId')::uuid,data);
 RETURN CASE WHEN data IS NULL THEN jsonb_build_object('status','unavailable') ELSE jsonb_build_object('status','ready','report',data,'expiresGameAt',ctx->>'expiresGameAt') END;
END $$;
COMMIT;
