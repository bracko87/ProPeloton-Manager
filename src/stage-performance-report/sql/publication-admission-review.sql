-- Private review: old eager-admission function intentionally disabled.
-- Only request_my_stage_report_v2 can admit a report for one authenticated team.
BEGIN;
CREATE FUNCTION public.enqueue_stage_reports_from_publication_v1(p_stage_id uuid,p_run_id uuid)
RETURNS integer LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT 0 $$;
REVOKE ALL ON FUNCTION public.enqueue_stage_reports_from_publication_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
