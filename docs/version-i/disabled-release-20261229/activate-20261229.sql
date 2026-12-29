-- Isolated review only. Does not enable the engine or change the current control row.
BEGIN;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='10s';
SET LOCAL search_path=pg_catalog,pg_temp;
LOCK TABLE private.version_i_control IN ACCESS EXCLUSIVE MODE;
DO $pre$
BEGIN
 IF EXISTS (SELECT FROM private.version_i_control WHERE enabled)
   OR (SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='private.version_i_control'::regclass
       AND conname='version_i_control_cutoff_check') IS DISTINCT FROM
       $expected$CHECK ((cutoff = '2000-01-26 00:00:00'::timestamp without time zone))$expected$
 THEN RAISE EXCEPTION 'Expected disabled control and reviewed fixed cutoff'; END IF;
 IF (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid='public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure)
      IS DISTINCT FROM '642a29be874871ec22a2714eb48c534f'
 THEN RAISE EXCEPTION 'Corrected recovery dispatcher is missing'; END IF;
END $pre$;
ALTER TABLE private.version_i_control DROP CONSTRAINT version_i_control_cutoff_check,
 ADD CONSTRAINT version_i_future_cutoff CHECK (isfinite(cutoff) AND cutoff >= timestamp '2000-01-26');
CREATE FUNCTION private.version_i_guard_assignment_boundary() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $guard$
DECLARE game_now timestamp;
BEGIN
 IF NOT NEW.enabled THEN RETURN NEW; END IF;
 IF TG_OP='UPDATE' AND OLD.enabled THEN
   IF (OLD.cutoff,OLD.revision) IS DISTINCT FROM (NEW.cutoff,NEW.revision)
   THEN RAISE EXCEPTION 'Disable assignments before changing the release'; END IF;
   RETURN NEW;
 END IF;
 game_now:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
 IF game_now IS NULL OR NEW.cutoff IS NULL OR NEW.cutoff<=game_now OR NOT isfinite(NEW.cutoff)
    OR NEW.revision IS DISTINCT FROM 'fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f'
 THEN RAISE EXCEPTION 'Approved revision and future game time required'; END IF;
 RETURN NEW;
END $guard$;
REVOKE ALL ON FUNCTION private.version_i_guard_assignment_boundary() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER version_i_guard_assignment_boundary BEFORE INSERT OR UPDATE ON private.version_i_control
 FOR EACH ROW EXECUTE FUNCTION private.version_i_guard_assignment_boundary();

-- Approved prospective activation; no existing stage/run reservation is modified.
DO $activate$
DECLARE cutoff_ts constant timestamp := timestamp '2000-02-09 07:00:00';
        target_stage constant uuid := '6494feaf-e98a-4f4d-8a60-f0ec8a6c9b61';
        updated_count integer;
BEGIN
 IF current_setting('TimeZone') <> 'UTC' THEN RAISE EXCEPTION 'Unexpected database timezone'; END IF;
 IF (SELECT count(*) FROM private.version_i_control WHERE singleton AND enabled IS FALSE AND revision='3668d217266411773650bb36b0411d6e082e0520' AND cutoff=timestamp '2000-01-26')<>1
 THEN RAISE EXCEPTION 'Unexpected control state'; END IF;
 IF EXISTS (SELECT FROM public.race_stage_simulation_runs WHERE status='running')
 OR EXISTS (SELECT FROM public.race_stage_safe_calculation_v1 WHERE status IN ('pending','running') OR lease_expires_at>clock_timestamp())
 OR EXISTS (SELECT FROM public.race_stage_automation_state WHERE last_status IN ('calculated_hidden','replay_live','claimed','calculating','running'))
 OR EXISTS (SELECT FROM private.version_i_stage WHERE revision IS NOT NULL AND revision<>'3668d217266411773650bb36b0411d6e082e0520')
 THEN RAISE EXCEPTION 'Production not idle or unexpected revision'; END IF;
 IF EXISTS (SELECT FROM (VALUES
 ('race_recovery_v1','a14fb01081c526fa2c85cc069188a4d9'),
 ('version_i_run_route','c87fb547d9f1570067beed005e361902'),
 ('version_i_discover_run_route','ed2ac9987ee4d50ab6bf3869c02fde8a'),
 ('universal_race_stage_claim_safe_step_v2','642a29be874871ec22a2714eb48c534f'),
 ('universal_race_stage_submit_calculation_v1','33346e1e053718e3bd067bfad8abf9f8')
 ) AS expected(proname,hash) WHERE NOT EXISTS (SELECT FROM pg_proc p WHERE p.pronamespace='public'::regnamespace AND p.proname=expected.proname AND md5(replace(p.prosrc,chr(13),''))=expected.hash))
 THEN RAISE EXCEPTION 'Production recovery or routing fingerprint changed'; END IF;
 IF NOT EXISTS (SELECT FROM public.race_stages s WHERE s.id=target_stage AND s.weather_cancelled IS FALSE AND public.race_stage_planned_start_game_at_v1(s.id)::timestamp=cutoff_ts)
 OR public.get_current_game_timestamp() AT TIME ZONE 'UTC' >= cutoff_ts
 OR EXISTS (SELECT FROM private.version_i_stage WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_stage_simulation_runs WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_stage_safe_calculation_v1 WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_safe_checkpoint_shards_v1 WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_stage_authoritative_runs WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_stage_calculation_quarantine_v1 WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_engine_mountain_pilot_audit_v1 WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM private.mountain_approval_v1 WHERE stage_id=target_stage)
 OR EXISTS (SELECT FROM public.race_stage_automation_state WHERE stage_id=target_stage AND (attempt_count IS DISTINCT FROM 0 OR simulation_run_id IS NOT NULL OR last_started_at IS NOT NULL OR last_published_at IS NOT NULL))
 THEN RAISE EXCEPTION 'Next stage is no longer eligible'; END IF;
 UPDATE private.version_i_control SET revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f',cutoff=cutoff_ts,enabled=true WHERE singleton AND enabled IS FALSE;
 GET DIAGNOSTICS updated_count=ROW_COUNT;
 IF updated_count<>1 THEN RAISE EXCEPTION 'Expected one activation row'; END IF;
END $activate$;
COMMIT;
