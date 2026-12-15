-- DRAFT ONLY. Apply to a disposable database after policy, hooks and notifications.
-- Defaults OFF. No opt-in or changes to race data during installation.
BEGIN;
CREATE TABLE private.registration_v2_rollout (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  enabled boolean NOT NULL DEFAULT false
);
INSERT INTO private.registration_v2_rollout(singleton,enabled) VALUES(true,false);
REVOKE ALL ON private.registration_v2_rollout FROM PUBLIC,anon,authenticated;
-- Activation is a controlled database-owner operation, not a service/browser RPC.
REVOKE ALL ON private.registration_v2_rollout FROM service_role;
CREATE OR REPLACE FUNCTION private.registration_v2_tick()
RETURNS void LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rec record; v_now timestamp:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
BEGIN
  IF NOT coalesce((SELECT enabled FROM private.registration_v2_rollout WHERE singleton),false) OR v_now IS NULL THEN RETURN; END IF;
  FOR rec IN SELECT rr.race_id FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
    WHERE r.status='scheduled' AND r.start_date::date>=v_now::date
      AND rr.applications_status IN ('scheduled','not_open','open')
      AND rr.metadata #>> '{registration_v2,version}' IS DISTINCT FROM '2'
      AND r.category IN ('1.1','1.2','1.HC','1.Pro','1.UWT','2.1','2.2','2.HC','2.Pro','2.UWT')
    ORDER BY r.start_date,rr.race_id FOR UPDATE OF rr SKIP LOCKED
  LOOP PERFORM private.registration_v2_enable_race(rec.race_id); END LOOP;
  PERFORM private.registration_v2_due_notices();
END $$;
REVOKE ALL ON FUNCTION private.registration_v2_tick() FROM PUBLIC,anon,authenticated;
-- Called under the public SECURITY DEFINER preselection scheduler's owner.
REVOKE ALL ON FUNCTION private.registration_v2_tick() FROM service_role;
DO $wire$
DECLARE d text; anchor text:='  perform private.registration_v2_review_due();';
BEGIN
  d:=pg_get_functiondef('public.process_race_application_preselection_v1()'::regprocedure);
  IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Registration v2 scheduler baseline changed'; END IF;
  EXECUTE replace(d,anchor,'  perform private.registration_v2_tick();'||chr(10)||anchor);
END $wire$;
COMMIT;
-- Explicit activation on isolated DB only after validation; do not enable on live.
-- UPDATE private.registration_v2_rollout SET enabled=true WHERE singleton;
-- Disabling stops new opt-ins and additional notices; it does not revert marked races.
