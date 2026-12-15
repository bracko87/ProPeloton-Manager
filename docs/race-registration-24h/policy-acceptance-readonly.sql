-- READ-ONLY policy acceptance fixture. Not a migration; no writes.
-- The Stage 1 timestamp is authoritative and all timestamps are in game time.
-- Existing season-start clamp is intentional. The transition override must
-- be persisted per race before changing the production deadline calculator.
WITH sample(race_start, expected_open, expected_close, expected_lock) AS (VALUES
 (timestamp '2000-01-15 12:00', date '2000-01-01', date '2000-01-14', timestamp '2000-01-15 09:00'),
 (timestamp '2000-01-16 12:30', date '2000-01-01', date '2000-01-09', timestamp '2000-01-15 12:30'),
 (timestamp '2000-01-31 16:00', date '2000-01-01', date '2000-01-24', timestamp '2000-01-30 16:00'),
 (timestamp '2000-02-01 14:00', date '2000-01-01', date '2000-01-25', timestamp '2000-01-31 14:00'),
 (timestamp '2000-03-20 09:15', date '2000-01-20', date '2000-03-13', timestamp '2000-03-19 09:15'),
 (timestamp '2001-01-15 12:00', date '2001-01-01', date '2001-01-14', timestamp '2001-01-15 09:00')
), calc AS (
 SELECT *,
 greatest(date_trunc('year',race_start)::date,race_start::date-60) AS opens,
 greatest(date_trunc('year',race_start)::date,race_start::date-
   CASE WHEN extract(month FROM race_start)=1 AND extract(day FROM race_start)<=15 THEN 1 ELSE 7 END) AS closes,
 race_start - CASE WHEN extract(month FROM race_start)=1 AND extract(day FROM race_start)<=15
   THEN interval '3 hours' ELSE interval '24 hours' END AS locks
 FROM sample
)
SELECT race_start, opens, closes, locks,
 (opens=expected_open AND closes=expected_close AND locks=expected_lock) AS passed,
 (locks-interval '1 second'<locks AND NOT(locks<locks)) AS exact_boundary_passed
FROM calc ORDER BY race_start;

-- Rollout audit: identify races for which D-7 would close an existing open
-- window immediately. Do not execute a recalculation or mutate rows here.
-- Restrict actual rollout to the regular club-race eligibility predicate.
SELECT r.start_date::date AS race_date, count(*) AS affected_races
FROM public.races r
JOIN public.race_entry_rules er ON er.race_id=r.id
WHERE r.status='scheduled' AND er.applications_status='open'
  AND er.application_deadline_policy='january_late_3day'
  AND r.start_date::date-7 <= public.get_current_game_date_date()
GROUP BY r.start_date::date ORDER BY race_date;
