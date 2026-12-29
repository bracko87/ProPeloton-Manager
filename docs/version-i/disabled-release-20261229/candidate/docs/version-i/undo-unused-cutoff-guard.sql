-- Pre-activation rollback only. Never reset a release boundary to fit an old check.
BEGIN;
SET LOCAL lock_timeout='2s';
LOCK TABLE private.version_i_control IN ACCESS EXCLUSIVE MODE;
DO $guard$
BEGIN
 IF EXISTS (SELECT FROM private.version_i_control WHERE enabled OR cutoff<>timestamp '2000-01-26')
 OR EXISTS (SELECT FROM private.version_i_stage WHERE revision='fb3fc5b64ca346d0c8b7a0c236cf114dcab3a38f')
 THEN RAISE EXCEPTION 'Keep the historical control state. Review separately'; END IF;
END $guard$;
DROP TRIGGER version_i_guard_assignment_boundary ON private.version_i_control;
DROP FUNCTION private.version_i_guard_assignment_boundary();
ALTER TABLE private.version_i_control DROP CONSTRAINT version_i_future_cutoff,
 ADD CONSTRAINT version_i_control_cutoff_check CHECK(cutoff=timestamp '2000-01-26');
COMMIT;
