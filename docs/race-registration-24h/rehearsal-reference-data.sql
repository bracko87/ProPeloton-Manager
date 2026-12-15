-- Rehearsal only. Two existing, non-user notification preference catalog rows.
-- A schema-only archive intentionally contains no rows; the real notification_types
-- FK requires these parent records before inserting the three new type definitions.
INSERT INTO public.notification_preference_groups(code,label,description,sort_order,is_active)
VALUES
 ('raceApplicationResults','Race application updates','Show the daily race-application overview plus application decisions and important application-rule changes.',2,true),
 ('racePreparation','Race preparation daily report','Show one daily Core status report for open, attention-required and finalised race preparations. Sports Director Advisory remains separate analytical advice.',4,true)
ON CONFLICT(code) DO NOTHING;
