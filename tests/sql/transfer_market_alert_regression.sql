-- Run only against the isolated fixture, after applying the new migration.
DO $test$
BEGIN
 IF public.transfer_refresh_market_alerts_v1() <> 3 THEN
   RAISE EXCEPTION 'expected one valid page-two rider, one free agent and one staff alert';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.transfer_market_alerts
    WHERE target_id='00000000-0000-0000-0000-000000000013'
      AND target_type='rider' AND target_name='Matching rider'
      AND match_fingerprint=md5('3000:active')) THEN
   RAISE EXCEPTION 'page two / enum role / fingerprint regression';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.transfer_market_alerts
    WHERE target_type='rider' AND target_name='Free Rider') OR
    NOT EXISTS (SELECT 1 FROM public.transfer_market_alerts
    WHERE target_type='staff' AND target_name='Staff Member') THEN
   RAISE EXCEPTION 'free agent or staff market regression';
 END IF;
 IF public.transfer_refresh_market_alerts_v1() <> 0 THEN
   RAISE EXCEPTION 'retry inserted duplicates';
 END IF;
 IF has_function_privilege('anon','public.transfer_refresh_market_alerts_v1()','EXECUTE')
    OR has_function_privilege('authenticated','public.transfer_refresh_market_alerts_v1()','EXECUTE')
    OR NOT has_function_privilege('service_role','public.transfer_refresh_market_alerts_v1()','EXECUTE') THEN
   RAISE EXCEPTION 'global worker execute grants regression';
 END IF;
 IF has_function_privilege('authenticated','control_center_private.transfer_alert_candidate_page_v1(text,uuid,integer)','EXECUTE') THEN
   RAISE EXCEPTION 'internal candidate adapter exposed';
 END IF;
 BEGIN
   DROP FUNCTION public.get_transfer_market_listings(integer,integer);
   RAISE EXCEPTION 'adapter failed to protect source RPC dependency';
 EXCEPTION WHEN dependent_objects_still_exist THEN NULL;
 END;
 UPDATE public.transfer_saved_searches
 SET criteria_json='{"search":"matching","role":"climber","hide_own":false,"only_active":false}'
 WHERE id='00000000-0000-0000-0000-000000000041';
 IF public.transfer_refresh_market_alerts_v1() <> 2 THEN
   RAISE EXCEPTION 'own/expired opt-in filters not respected';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.transfer_market_alerts
    WHERE target_name='Matching expired' AND match_fingerprint=md5('4000:expired')
      AND message LIKE '%expired%') THEN
   RAISE EXCEPTION 'expired listing incorrectly labelled available';
 END IF;
 IF public.transfer_refresh_market_alerts_v1() <> 0 THEN
   RAISE EXCEPTION 'retry after filter change inserted duplicates';
 END IF;
END;
$test$;
