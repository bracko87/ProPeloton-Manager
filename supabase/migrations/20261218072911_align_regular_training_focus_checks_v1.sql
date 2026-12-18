-- Align persistent regular-training focus checks with both training screens and the daily training engine.
-- Resistance, Race IQ and Teamwork were supported by the engine but rejected on save.
-- Preserve every existing allowed focus and all ownership policies, foreign keys and other checks.
set local lock_timeout = '5s';

alter table public.club_regular_training_defaults
  drop constraint club_regular_training_defaults_focus_chk,
  add constraint club_regular_training_defaults_focus_chk
    check (focus_code in ('general', 'endurance', 'sprint', 'climbing', 'flat', 'time_trial', 'recovery', 'day_off', 'resistance', 'race_iq', 'teamwork'));

alter table public.rider_regular_training_plans
  drop constraint rider_regular_training_plans_focus_chk,
  add constraint rider_regular_training_plans_focus_chk
    check (focus_code in ('general', 'endurance', 'sprint', 'climbing', 'flat', 'time_trial', 'recovery', 'day_off', 'resistance', 'race_iq', 'teamwork'));
