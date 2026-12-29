-- Review only: install atomically with verified reporting producer.
-- All report writers must be audited before removing this trigger.
-- Keep season-transition protection and unique booking/date indexes intact.
DROP TRIGGER IF EXISTS trg_sync_training_camp_activity_from_report ON public.training_camp_daily_reports;
-- No report insert should mutate rider_daily_activity.
-- Existing explicit repair functions are not changed by this candidate.
