-- PRIVATE RELEASE REVIEW. Do not execute automatically or on hosted PPM.
-- Automatic capture is disabled at both DB and worker gates. No scheduler change.
BEGIN;
SET LOCAL lock_timeout='100ms';
SET LOCAL statement_timeout='5s';
DO $guard$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id<>'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid)
 THEN RAISE EXCEPTION 'LECO-only pilot required'; END IF;
 IF coalesce((SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=to_regprocedure('private.stage_report_with_compact_sections_v1(uuid,uuid,uuid,jsonb)')),'missing') <> '5d84b7250df62bd7a6b77e459f258852' THEN RAISE EXCEPTION 'Unexpected compact reader'; END IF;
END $guard$;
ALTER TABLE private.stage_report_compact_sections_v1 ADD COLUMN capture_output_hash text CHECK(capture_output_hash IS NULL OR capture_output_hash ~ '^[0-9a-f]{32}$');
CREATE FUNCTION private.stage_report_auto_capture_enabled_v1() RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$ SELECT false $$;
REVOKE ALL ON FUNCTION private.stage_report_auto_capture_enabled_v1() FROM PUBLIC,anon,authenticated,service_role;

-- Called once after a successful committed hidden calculation receipt. Service-only.
-- Does not read the simulation summary, touch race state, create a report/job, or debit.
CREATE FUNCTION public.capture_stage_report_sections_v1(p_stage_id uuid,p_team_id uuid,p_run_id uuid,p_output_hash text,p_sections jsonb)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET lock_timeout='50ms' AS $fn$
DECLARE st record; game_now timestamp; roster jsonb; k text; lim integer; row_data jsonb;
BEGIN
 IF NOT private.stage_report_auto_capture_enabled_v1() OR p_team_id IS DISTINCT FROM 'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7'::uuid
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_rollout_v2 WHERE singleton AND NOT allow_all)
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_pilot_teams_v2 WHERE team_id=p_team_id)
 OR NOT EXISTS(SELECT 1 FROM public.clubs c JOIN auth.users u ON c.owner_user_id=u.id WHERE c.id=p_team_id AND c.deleted_at IS NULL AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE)
 OR p_output_hash IS NULL OR p_output_hash !~ '^[0-9a-f]{32}$'
 OR p_sections IS NULL OR octet_length(p_sections::text)>65536
 OR p_sections->>'version' IS DISTINCT FROM '1'
 OR p_sections->>'stageId' IS DISTINCT FROM p_stage_id::text OR p_sections->>'teamId' IS DISTINCT FROM p_team_id::text OR p_sections->>'runId' IS DISTINCT FROM p_run_id::text
 OR NOT pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))
 OR NOT private.stage_report_lightweight_capacity_v1()
 OR EXISTS(SELECT 1 FROM public.race_stage_team_report_jobs WHERE lease_token IS NOT NULL AND lease_until>clock_timestamp())
 OR NOT EXISTS(SELECT 1 FROM private.stage_report_click_gate_v1 WHERE singleton AND next_at<=clock_timestamp())
 THEN RETURN false; END IF;
 SELECT s.scheduled_game_at INTO st FROM public.race_stage_automation_state s
 WHERE s.stage_id=p_stage_id AND s.simulation_run_id=p_run_id AND s.last_status='calculated_hidden'
 AND s.details->>'output_hash_md5'=p_output_hash AND s.details->'verification_only'='false'::jsonb AND s.details->'manifest_ready'='true'::jsonb;
 IF NOT FOUND THEN RETURN false; END IF;
 game_now:=public._get_current_game_clock_ts();
 -- Scope to the imminently scheduled stage, never a historical backfill.
 IF game_now IS NULL OR st.scheduled_game_at IS NULL OR abs(extract(epoch FROM (st.scheduled_game_at-game_now)))>86400 THEN RETURN false; END IF;
 roster:=p_sections->'participantIds';
 IF jsonb_typeof(roster) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
 IF jsonb_array_length(roster)<1 OR jsonb_array_length(roster)>16 THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(roster) rid WHERE rid !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') OR (SELECT count(DISTINCT value) FROM jsonb_array_elements_text(roster))<>jsonb_array_length(roster) THEN RETURN false; END IF;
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
 -- One provisional capture; access stays blocked until authoritative publication
 -- and validates the exact official roster/hash. One-day grace for delayed publication.
 INSERT INTO private.stage_report_compact_sections_v1(stage_id,team_id,simulation_run_id,sections,expires_game_at,capture_output_hash)
 VALUES(p_stage_id,p_team_id,p_run_id,p_sections,st.scheduled_game_at+interval '8 days',p_output_hash)
 ON CONFLICT(stage_id,team_id,simulation_run_id) DO NOTHING;
 IF NOT FOUND THEN RETURN false; END IF;
 DELETE FROM private.stage_report_compact_sections_v1 WHERE (stage_id,team_id,simulation_run_id) IN
 (SELECT stage_id,team_id,simulation_run_id FROM private.stage_report_compact_sections_v1 WHERE expires_game_at<=game_now ORDER BY expires_game_at,stage_id,team_id,simulation_run_id LIMIT 5 FOR UPDATE SKIP LOCKED);
 UPDATE private.stage_report_click_gate_v1 SET next_at=greatest(next_at,clock_timestamp()+interval '5 seconds') WHERE singleton;
 RETURN true;
EXCEPTION WHEN lock_not_available OR invalid_datetime_format OR datetime_field_overflow THEN RETURN false;
END $fn$;
REVOKE ALL ON FUNCTION public.capture_stage_report_sections_v1(uuid,uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.capture_stage_report_sections_v1(uuid,uuid,uuid,text,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION private.stage_report_with_compact_sections_v1(p_stage_id uuid,p_team_id uuid,p_run_id uuid,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $fn$
DECLARE d jsonb; roster jsonb; k text; merged jsonb; d_commands jsonb; d_recovery jsonb;
BEGIN
 IF p_payload->>'evidenceSource' IS DISTINCT FROM 'official_stage_rows_v1' THEN RETURN p_payload; END IF;
 SELECT sections INTO d FROM private.stage_report_compact_sections_v1 WHERE stage_id=p_stage_id AND team_id=p_team_id AND simulation_run_id=p_run_id AND expires_game_at>public._get_current_game_clock_ts()
 AND (capture_output_hash IS NULL OR EXISTS(
  SELECT 1 FROM public.race_stage_automation_state s
  JOIN public.race_stage_authoritative_runs a ON a.stage_id=s.stage_id AND a.race_id=s.race_id AND a.simulation_run_id=s.simulation_run_id
  WHERE s.stage_id=p_stage_id AND s.simulation_run_id=p_run_id AND s.last_status='published'
  AND s.details->>'output_hash_md5'=capture_output_hash AND s.details->'results_published'='true'::jsonb
  AND s.details->'official_outputs_persisted'='true'::jsonb AND s.details->'publication_pending'='false'::jsonb));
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
COMMIT;
