-- Review candidate only. Apply to empty report tables before enabling workers.
BEGIN;
ALTER TABLE public.race_stage_team_reports ADD COLUMN expires_game_at timestamp without time zone NOT NULL;
ALTER TABLE public.race_stage_team_report_jobs ADD COLUMN expires_game_at timestamp without time zone NOT NULL;
CREATE INDEX race_stage_team_reports_expiry_idx ON public.race_stage_team_reports(expires_game_at,id);
CREATE INDEX race_stage_team_report_jobs_expiry_idx ON public.race_stage_team_report_jobs(expires_game_at,id);
-- Internal cleanup statements must run in one transaction under the same worker
-- advisory lock, with the authoritative game timestamp bound as $1.
-- No race source table is modified.
COMMIT;
