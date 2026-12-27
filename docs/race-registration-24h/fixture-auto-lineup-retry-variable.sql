-- Disposable smoke test for the guarded v_attempt declaration migration.
\set ON_ERROR_STOP on
CREATE SCHEMA private;
CREATE TABLE public.race_preparations(id uuid);
CREATE FUNCTION private.complete_regular_race_lineup_v1(p_entry_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'public','private','pg_temp'
AS $function$
DECLARE
  e record; prep public.race_preparations%rowtype;
  eligible uuid[]; chosen uuid[]; retained int; added int; target_count int;
  result jsonb; old_squad text:=current_setting('app.race_prep_participating_club_id',true);
  old_role text:=current_setting('request.jwt.claim.role',true);
  v_leader uuid; v_asset_table text; v_asset record; v_replacement uuid; v_snapshot jsonb;
BEGIN
  FOR v_attempt IN 1..16 LOOP
    NULL;
  END LOOP;
  RETURN jsonb_build_object('success',true);
END;
$function$;

\i supabase/migrations/20261227203000_fix_registration_v2_auto_lineup_retry_variable.sql

DO $assert$
DECLARE d text;
BEGIN
  SELECT pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure) INTO d;
  IF position('v_attempt integer' IN d)=0 THEN
    RAISE EXCEPTION 'v_attempt declaration missing after migration';
  END IF;
  IF (private.complete_regular_race_lineup_v1(gen_random_uuid())->>'success')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Patched function did not execute';
  END IF;
END
$assert$;
