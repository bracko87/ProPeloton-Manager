-- Review candidate only. Test privately before production.
BEGIN;
SET LOCAL lock_timeout = '3s';
DO $patch$
DECLARE
 d text := pg_get_functiondef('public.universal_race_calculation_guard_v1()'::regprocedure);
 anchor text := '    v_recovery_needed := v_recovery_needed + 1;';
 replacement text := $body$    -- Quarantine exclusion v1
    if exists (select 1 from public.race_stage_calculation_quarantine_v1 q where q.stage_id = v_stage.stage_id) then
      continue;
    end if;

    v_recovery_needed := v_recovery_needed + 1;$body$;
BEGIN
 IF position('Quarantine exclusion v1' in d)>0 THEN RETURN; END IF;
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor) <> 1 THEN RAISE EXCEPTION 'Unexpected guard definition'; END IF;
 EXECUTE replace(d,anchor,replacement);
END;
$patch$;
COMMIT;
