-- Review only. Does not delete reports or reverse completed bookings.
BEGIN;
SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
DO $$
DECLARE original text; anchor text:=E'PERFORM private.development_v29_produce_training_day();\n    PERFORM private.training_camp_daily_lifecycle_v1();';
BEGIN
 SELECT pg_get_functiondef('public.process_daily_tick()'::regprocedure) INTO original;
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected scheduler definition'; END IF;
 EXECUTE replace(original,anchor,'PERFORM private.development_v29_produce_training_day();');
END $$;
CREATE TRIGGER trg_sync_training_camp_activity_from_report AFTER INSERT ON public.training_camp_daily_reports FOR EACH ROW EXECUTE FUNCTION public.trg_sync_training_camp_activity_from_report();
DROP FUNCTION private.training_camp_daily_lifecycle_v1();
DROP FUNCTION private.training_camp_report_from_activity_v1(uuid,date);
DROP FUNCTION private.training_camp_v29_watermark_v1(uuid,date,date);
COMMIT;
