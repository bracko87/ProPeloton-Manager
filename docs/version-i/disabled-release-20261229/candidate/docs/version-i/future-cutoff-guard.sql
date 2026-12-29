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
COMMIT;
