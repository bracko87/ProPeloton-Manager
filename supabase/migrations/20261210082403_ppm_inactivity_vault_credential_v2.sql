DO $vault$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM vault.secrets WHERE name='ppm_team_inactivity_cron_secret_v2') THEN
   PERFORM vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),'ppm_team_inactivity_cron_secret_v2','ProPeloton inactivity scheduler shared credential; never expose to clients');
 END IF;
END $vault$;
CREATE OR REPLACE FUNCTION public.ppm_validate_inactivity_cron_secret_v2(p_secret text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 SELECT coalesce(length(p_secret)=64,false) AND EXISTS (
   SELECT 1 FROM vault.decrypted_secrets
   WHERE name='ppm_team_inactivity_cron_secret_v2'
     AND extensions.digest(decrypted_secret,'sha256')=extensions.digest(p_secret,'sha256')
 )
$function$;
REVOKE ALL ON FUNCTION public.ppm_validate_inactivity_cron_secret_v2(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.ppm_validate_inactivity_cron_secret_v2(text) TO service_role;
