-- Review candidate only; apply after storage-review.sql in isolated database.
BEGIN;
CREATE TABLE public.race_stage_team_report_jobs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 race_id uuid NOT NULL,
 stage_id uuid NOT NULL,
 team_id uuid NOT NULL REFERENCES public.clubs(id),
 simulation_run_id uuid NOT NULL REFERENCES public.race_stage_simulation_runs(id),
 report_version integer NOT NULL CHECK(report_version > 0),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','completed','failed')),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 3),
 next_attempt_at timestamptz NOT NULL DEFAULT now(),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(stage_id,team_id,simulation_run_id,report_version),
 CHECK(status <> 'pending' OR attempts < 3)
);
CREATE INDEX race_stage_team_report_jobs_pending_idx ON public.race_stage_team_report_jobs(next_attempt_at,id) WHERE status='pending';
ALTER TABLE public.race_stage_team_report_jobs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.race_stage_team_report_jobs FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.race_stage_team_report_jobs TO service_role;
COMMIT;
