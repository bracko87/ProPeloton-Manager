-- Fix missing retry-loop variable in the V2 automatic lineup finalizer.
-- Guarded source-level patch: only applies to the bounded-retry function shape.
BEGIN;

DO $migration$
DECLARE
  v_definition text;
  v_old text := '  v_leader uuid; v_asset_table text; v_asset record; v_replacement uuid; v_snapshot jsonb;';
  v_new text := '  v_attempt integer; v_leader uuid; v_asset_table text; v_asset record; v_replacement uuid; v_snapshot jsonb;';
BEGIN
  SELECT pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure)
    INTO v_definition;

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Registration V2 automatic lineup function is missing';
  END IF;

  IF position('FOR v_attempt IN 1..16 LOOP' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Unexpected automatic lineup function version: bounded retry loop not found';
  END IF;

  IF position(v_new IN v_definition) > 0 THEN
    RAISE NOTICE 'Automatic lineup retry variable is already declared; no change needed';
    RETURN;
  END IF;

  IF position(v_old IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Unexpected automatic lineup DECLARE block; refusing an unsafe patch';
  END IF;

  v_definition := replace(v_definition, v_old, v_new);

  IF position(v_new IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Automatic lineup retry variable declaration patch did not apply';
  END IF;

  EXECUTE v_definition;
END
$migration$;

COMMIT;
