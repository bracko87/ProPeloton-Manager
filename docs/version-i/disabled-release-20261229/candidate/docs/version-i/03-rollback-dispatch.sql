-- Isolated review only. Never changes assignments.
BEGIN;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
SET LOCAL search_path=pg_catalog,pg_temp;
DO $guard$
BEGIN
  LOCK TABLE private.version_i_control IN SHARE MODE;
  IF EXISTS (SELECT FROM private.version_i_control WHERE enabled IS DISTINCT FROM false)
    OR EXISTS (SELECT FROM private.version_i_stage WHERE revision IS NOT NULL AND revision NOT IN ('3668d217266411773650bb36b0411d6e082e0520','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'))
  THEN RAISE EXCEPTION 'Assignments are enabled or an unrecognized pin exists'; END IF;
  IF EXISTS (SELECT FROM public.race_stage_safe_calculation_v1
             WHERE status='running' AND lease_token IS NOT NULL AND lease_expires_at>clock_timestamp())
  THEN RAISE EXCEPTION 'Active calculation lease. Defer the change'; END IF;
END $guard$;
DO $drain$
BEGIN
  IF EXISTS (SELECT FROM private.version_i_stage p WHERE p.revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
       AND (NOT EXISTS (SELECT FROM public.race_stage_authoritative_runs a WHERE a.stage_id=p.stage_id)
         OR EXISTS (SELECT FROM public.race_stage_safe_calculation_v1 s WHERE s.stage_id=p.stage_id AND s.status<>'completed')
         OR EXISTS (SELECT FROM public.race_stage_simulation_runs r WHERE r.stage_id=p.stage_id AND r.status='running')))
  THEN RAISE EXCEPTION 'Corrected stages still require the new workers'; END IF;
END $drain$;
-- Corrected claims can start with the existing bounded incident worker.
DO $bounded$
DECLARE
  target regprocedure := 'public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure;
  definition text;
BEGIN
  IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '642a29be874871ec22a2714eb48c534f'
    THEN RAISE EXCEPTION 'Unexpected claim before bounded incident change'; END IF;
  definition := pg_get_functiondef(target);
  definition := replace(definition,$old$case when initial_corrected_incidents then 'bounded_first_attempt' else 'bounded_retry' end,jsonb_build_object('request',request_id$old$,$new$'bounded_retry',jsonb_build_object('request',request_id$new$);
  definition := replace(definition,$old$      if initial_corrected_incidents and (
        source->>'selectedEngineLaneV1' is distinct from 'v1_terrain_i'
        or source->>'selectedEngineSourceCommit' is distinct from 'fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
        or source->>'terrainPilotRunId' is distinct from v_row.simulation_run_id::text
      ) then raise exception 'Unexpected initial incident checkpoint'; end if;
      if (source->>$old$,$new$      if (source->>$new$);
  definition := replace(definition,$old$v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor' or initial_corrected_incidents$old$,$new$v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor'$new$);
  definition := replace(definition,$old$  -- Only use the small routing and phase records before the heartbeat replaces the phase.
  -- Resumed rider and team batches must not reparse the full checkpoint here.
  if v_row.step=8 and v_row.step_attempt_count=0 then
    select exists (
      select from private.version_i_stage pin
      join public.race_stage_simulation_runs run on run.stage_id=pin.stage_id
      where pin.stage_id=v_row.stage_id and run.id=v_row.simulation_run_id
        and pin.revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
        and run.result_summary_json->>'survival_phase'='safe_mode_step_7_complete'
    ) into initial_corrected_incidents;
  end if;
  perform public.universal_race_stage_survival_heartbeat_v1($old$,$new$  perform public.universal_race_stage_survival_heartbeat_v1($new$);
  definition := replace(definition,$old$  v_token uuid := gen_random_uuid();
  initial_corrected_incidents boolean := false;$old$,$new$  v_token uuid := gen_random_uuid();$new$);
  EXECUTE definition;
  IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'a0123ba959349ed621c657c492bfbb09'
    THEN RAISE EXCEPTION 'Bounded incident change failed verification'; END IF;
END $bounded$;
-- Preserve the installed claim's timeout, retry limits and recovery policy.
DO $patch$
DECLARE
  target regprocedure := 'public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure;
  before_hash constant text := 'a0123ba959349ed621c657c492bfbb09';
  after_hash constant text := 'aca11eceba62849a78d62e15f3998299';
  needle constant text := $match$source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit' in ('3668d217266411773650bb36b0411d6e082e0520','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f')$match$;
  replacement constant text := $match$source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit'='3668d217266411773650bb36b0411d6e082e0520'$match$;
  definition text;
  src text;
BEGIN
  SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,src FROM pg_proc WHERE oid=target;
  IF md5(replace(src,chr(13),''))<>before_hash OR cardinality(string_to_array(definition,needle))<>2
  THEN RAISE EXCEPTION 'Bounded recovery implementation changed. Reconcile before continuing'; END IF;
  EXECUTE replace(definition,needle,replacement);
  IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=target) IS DISTINCT FROM after_hash
  THEN RAISE EXCEPTION 'Unexpected recovery patch result'; END IF;
END $patch$;
COMMIT;
