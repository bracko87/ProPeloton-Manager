-- Private review only. Not a migration; do not execute until release approval.
BEGIN;
CREATE FUNCTION public.version_i_discover_run_route(p_stage uuid,p_run uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO pg_catalog,pg_temp
AS $function$
DECLARE
  assigned text;
BEGIN
  IF p_stage IS NULL OR p_run IS NULL THEN
    RAISE EXCEPTION 'Unexpected pilot identity';
  END IF;
  SELECT revision INTO assigned
  FROM private.version_i_stage WHERE stage_id=p_stage FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Missing stage reservation'; END IF;
  -- Delegate all existing identity, ownership and revision checks.
  RETURN public.version_i_run_route(p_stage,p_run,assigned,NULL::uuid[]);
END;
$function$;
REVOKE ALL ON FUNCTION public.version_i_discover_run_route(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.version_i_discover_run_route(uuid,uuid) TO service_role;
COMMIT;
