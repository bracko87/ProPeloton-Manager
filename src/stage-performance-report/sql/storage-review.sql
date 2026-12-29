-- Review candidate only. Do not apply to production before approval.
BEGIN;
CREATE TABLE public.race_stage_team_reports (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 race_id uuid NOT NULL,
 stage_id uuid NOT NULL,
 team_id uuid NOT NULL REFERENCES public.clubs(id),
 simulation_run_id uuid NOT NULL REFERENCES public.race_stage_simulation_runs(id),
 report_version integer NOT NULL CHECK (report_version > 0),
 report_data jsonb NOT NULL CHECK (jsonb_typeof(report_data) = 'object'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(stage_id,team_id,simulation_run_id,report_version),
 CHECK (report_data ? 'teamId' AND report_data->>'teamId' = team_id::text),
 CHECK (report_data ? 'reportVersion' AND report_data->>'reportVersion' = report_version::text)
);
ALTER TABLE public.race_stage_team_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_team_reports FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.race_stage_team_reports TO service_role;
COMMIT;
