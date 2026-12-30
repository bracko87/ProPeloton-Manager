-- Review candidate only. Do not install on production before integration and load tests.
BEGIN;
CREATE FUNCTION public.capture_stage_report_publication_transition_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF NEW.last_status IS DISTINCT FROM 'published'
 OR NEW.simulation_run_id IS NULL
 OR NEW.details->'results_published' IS DISTINCT FROM 'true'::jsonb
 OR NEW.details->'official_outputs_persisted' IS DISTINCT FROM 'true'::jsonb
 OR NEW.details->'publication_pending' IS DISTINCT FROM 'false'::jsonb
 OR NEW.last_published_at IS NULL THEN RETURN NEW; END IF;
 IF OLD.simulation_run_id IS NOT DISTINCT FROM NEW.simulation_run_id
 AND OLD.last_status='published'
 AND OLD.details->'results_published'='true'::jsonb
 AND OLD.details->'official_outputs_persisted'='true'::jsonb
 AND OLD.details->'publication_pending'='false'::jsonb
 AND OLD.last_published_at IS NOT NULL THEN RETURN NEW; END IF;
 -- Optional feature must not abort official race publication on ordinary capture failure.
 BEGIN
 PERFORM set_config('lock_timeout','100ms',true);
 PERFORM public.capture_stage_report_publication_clock_v1(NEW.stage_id,NEW.race_id,NEW.simulation_run_id);
 EXCEPTION WHEN OTHERS THEN
 RAISE WARNING 'stage report publication capture failed: %',SQLSTATE;
 END;
 RETURN NEW;
END $$;
-- Restore caller lock_timeout automatically at function exit.
ALTER FUNCTION public.capture_stage_report_publication_transition_v1() SET lock_timeout='100ms';
REVOKE ALL ON FUNCTION public.capture_stage_report_publication_transition_v1() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER stage_report_publication_transition_review
 AFTER UPDATE OF last_status,details,simulation_run_id ON public.race_stage_automation_state
 FOR EACH ROW EXECUTE FUNCTION public.capture_stage_report_publication_transition_v1();
COMMIT;
