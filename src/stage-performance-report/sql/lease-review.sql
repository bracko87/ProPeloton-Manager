-- Review candidate only; not a production migration.
-- Apply after retention-review.sql to empty report job tables.
BEGIN;
ALTER TABLE public.race_stage_team_report_jobs
 ADD COLUMN lease_token uuid,
 ADD COLUMN lease_until timestamptz,
 ADD CONSTRAINT report_job_lease_pair CHECK ((lease_token IS NULL) = (lease_until IS NULL)),
 ADD CONSTRAINT report_job_lease_pending CHECK (lease_token IS NULL OR status='pending');
-- Enforce one leased job globally, including expired leases until recovered.
CREATE UNIQUE INDEX report_job_single_lease_idx
 ON public.race_stage_team_report_jobs ((true)) WHERE lease_token IS NOT NULL;
CREATE INDEX report_job_lease_expiry_idx
 ON public.race_stage_team_report_jobs (lease_until) WHERE lease_token IS NOT NULL;
COMMIT;
