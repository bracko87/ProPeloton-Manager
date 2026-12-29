BEGIN;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
DO $idle$ BEGIN IF NOT coalesce((SELECT idle_preflight_passed FROM (with checks as (with state as (select enabled,revision, (select count(*) from private.version_i_stage where revision is not null and revision<>'3668d217266411773650bb36b0411d6e082e0520') other_pins, (select count(*) from public.race_stage_safe_calculation_v1 where status in ('running','pending')) active, (select jsonb_object_agg(proname,md5(replace(prosrc,chr(13),''))) from pg_proc where pronamespace='public'::regnamespace and proname in ('universal_race_stage_claim_safe_step_v2','universal_race_stage_submit_calculation_v1','version_i_discover_run_route','version_i_run_route','race_recovery_v1')) as hashes from private.version_i_control) select count(*)=1 and coalesce(bool_and(enabled is false and revision='3668d217266411773650bb36b0411d6e082e0520' and other_pins=0 and active=0 and hashes='{"race_recovery_v1":"a14fb01081c526fa2c85cc069188a4d9","version_i_run_route":"c87fb547d9f1570067beed005e361902","version_i_discover_run_route":"ed2ac9987ee4d50ab6bf3869c02fde8a","universal_race_stage_claim_safe_step_v2":"aca11eceba62849a78d62e15f3998299","universal_race_stage_submit_calculation_v1":"dd14753280797fc3739aedf0c35e4a13"}'::jsonb),false) as baseline_ok,
(select count(*)=2 from pg_trigger where tgrelid='public.race_stage_simulation_runs'::regclass and tgname in ('pin_version_i_claim','version_i_submission') and tgenabled in ('O','A')) triggers_ok,
(select bool_and(has_function_privilege('service_role',f,'execute') and not has_function_privilege('anon',f,'execute') and not has_function_privilege('authenticated',f,'execute')) from unnest(array['public.version_i_discover_run_route(uuid,uuid)'::regprocedure,'public.version_i_run_route(uuid,uuid,text,uuid[])'::regprocedure,'public.race_recovery_v1(uuid,uuid,uuid,text,jsonb)'::regprocedure]) as x(f)) grants_ok,
(select count(*) from public.race_stage_automation_state where last_status in ('replay_live','calculated_hidden')) as previews_or_replays from state),
activity as (
select (select count(*) from public.race_stage_simulation_runs where status='running') running_runs,
(select count(*) from public.race_stage_automation_state where last_status in ('claimed','calculating','running')) calculating_stages,
(select count(*) from public.race_stage_safe_calculation_v1 where lease_token is not null and lease_expires_at>clock_timestamp()) live_leases)
select *, (baseline_ok and triggers_ok and grants_ok and previews_or_replays=0 and running_runs=0 and calculating_stages=0 and live_leases=0) as idle_preflight_passed
from checks cross join activity) AS preflight),false) THEN RAISE EXCEPTION 'Production not idle or baseline changed'; END IF; END $idle$;
-- Isolated review only. Never changes assignments.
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
DO $acl$
DECLARE f regprocedure;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.version_i_discover_run_route(uuid,uuid)'::regprocedure,
    'public.version_i_run_route(uuid,uuid,text,uuid[])'::regprocedure,
    'public.race_recovery_v1(uuid,uuid,uuid,text,jsonb)'::regprocedure
  ] LOOP
    IF has_function_privilege('anon',f,'execute') OR has_function_privilege('authenticated',f,'execute')
       OR NOT has_function_privilege('service_role',f,'execute')
    THEN RAISE EXCEPTION 'Unexpected grants on %',f; END IF;
  END LOOP;
  IF (SELECT count(*) FROM pg_trigger
      WHERE tgrelid='public.race_stage_simulation_runs'::regclass
      AND tgname IN ('pin_version_i_claim','version_i_submission') AND tgenabled IN ('O','A'))<>2
  THEN RAISE EXCEPTION 'Reservation or submission guard unavailable'; END IF;
END $acl$;
-- Preserve the installed claim's timeout, retry limits and recovery policy.
DO $patch$
DECLARE
  target regprocedure := 'public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure;
  before_hash constant text := 'aca11eceba62849a78d62e15f3998299';
  after_hash constant text := 'a0123ba959349ed621c657c492bfbb09';
  needle constant text := $match$source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit'='3668d217266411773650bb36b0411d6e082e0520'$match$;
  replacement constant text := $match$source->>'selectedEngineLaneV1'='v1_terrain_i' and source->>'selectedEngineSourceCommit' in ('3668d217266411773650bb36b0411d6e082e0520','fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f')$match$;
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
-- Corrected claims can start with the existing bounded incident worker.
DO $bounded$
DECLARE
  target regprocedure := 'public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure;
  definition text;
BEGIN
  IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'a0123ba959349ed621c657c492bfbb09'
    THEN RAISE EXCEPTION 'Unexpected claim before bounded incident change'; END IF;
  definition := pg_get_functiondef(target);
  definition := replace(definition,$old$  v_token uuid := gen_random_uuid();$old$,$new$  v_token uuid := gen_random_uuid();
  initial_corrected_incidents boolean := false;$new$);
  definition := replace(definition,$old$  perform public.universal_race_stage_survival_heartbeat_v1($old$,$new$  -- Only use the small routing and phase records before the heartbeat replaces the phase.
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
  perform public.universal_race_stage_survival_heartbeat_v1($new$);
  definition := replace(definition,$old$v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor'$old$,$new$v_row.step_attempt_count>=1 or v_row.checkpoint_json ? 'incidentCursor' or initial_corrected_incidents$new$);
  definition := replace(definition,$old$      if (source->>$old$,$new$      if initial_corrected_incidents and (
        source->>'selectedEngineLaneV1' is distinct from 'v1_terrain_i'
        or source->>'selectedEngineSourceCommit' is distinct from 'fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
        or source->>'terrainPilotRunId' is distinct from v_row.simulation_run_id::text
      ) then raise exception 'Unexpected initial incident checkpoint'; end if;
      if (source->>$new$);
  definition := replace(definition,$old$'bounded_retry',jsonb_build_object('request',request_id$old$,$new$case when initial_corrected_incidents then 'bounded_first_attempt' else 'bounded_retry' end,jsonb_build_object('request',request_id$new$);
  EXECUTE definition;
  IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '642a29be874871ec22a2714eb48c534f'
    THEN RAISE EXCEPTION 'Bounded incident change failed verification'; END IF;
END $bounded$;
-- Isolated review only. Never run on production without separate approval.
-- Preserves all existing submission validation and recovery behavior.
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
SET LOCAL search_path=pg_catalog,pg_temp;
DO $patch$
DECLARE
  target regprocedure := 'public.universal_race_stage_submit_calculation_v1(uuid,uuid,jsonb,jsonb)'::regprocedure;
  before_hash constant text := 'dd14753280797fc3739aedf0c35e4a13';
  after_hash constant text := '33346e1e053718e3bd067bfad8abf9f8';
  needle constant text := $match$    update public.race_stage_simulation_runs
       set status='running', failed_at=null, error_message=null,$match$;
  replacement constant text := $match$    -- An identical late submit must not reopen an officially published stage.
    if v_run.status='completed' or exists (
      select 1 from public.race_stage_authoritative_runs a where a.stage_id=p_stage_id
    ) then
      if v_run.status='completed' and exists (
        select 1 from public.race_stage_authoritative_runs a
        where a.stage_id=p_stage_id and a.simulation_run_id=p_simulation_run_id
      ) then
        return jsonb_build_object(
          'status','already_published',
          'stage_id',p_stage_id,
          'race_id',v_run.race_id,
          'simulation_run_id',p_simulation_run_id,
          'input_hash_md5',v_input_hash,
          'output_hash_md5',v_output_hash,
          'phase11_manifest_ready',true,
          'idempotent_duplicate_submit',true
        );
      end if;
      raise exception 'Official authority or completed run conflicts with duplicate submission; supervised review required.';
    end if;

    update public.race_stage_simulation_runs
       set status='running', failed_at=null, error_message=null,$match$;
  definition text;
  src text;
BEGIN
  IF EXISTS(SELECT FROM public.race_stage_safe_calculation_v1 WHERE status='running' AND lease_token IS NOT NULL AND lease_expires_at>clock_timestamp()) THEN
    RAISE EXCEPTION 'Active calculation lease. Defer the change';
  END IF;
  SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,src FROM pg_proc WHERE oid=target;
  IF md5(src)<>before_hash OR cardinality(string_to_array(definition,needle))<>2 THEN
    RAISE EXCEPTION 'Submission implementation changed. Reconcile before continuing';
  END IF;
  EXECUTE replace(definition,needle,replacement);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM after_hash THEN
    RAISE EXCEPTION 'Unexpected submission patch result';
  END IF;
END $patch$;

COMMIT;