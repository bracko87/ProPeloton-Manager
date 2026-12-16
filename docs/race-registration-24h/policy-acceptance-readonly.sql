-- READ-ONLY policy acceptance fixture. Not a migration; no writes.
-- All dates and timestamps are in game time. Rollout exceptions must be persisted.
WITH sample(race_start, expected_open, expected_preliminary, expected_final, expected_lock) AS (VALUES
 (timestamp '2000-01-15 12:00', date '2000-01-01', null::date, date '2000-01-14', timestamp '2000-01-15 09:00'),
 (timestamp '2000-01-16 12:30', date '2000-01-01', null::date, date '2000-01-02', timestamp '2000-01-15 12:30'),
 (timestamp '2000-01-22 13:00', date '2000-01-01', null::date, date '2000-01-08', timestamp '2000-01-21 13:00'),
 (timestamp '2000-01-31 16:00', date '2000-01-01', date '2000-01-10', date '2000-01-17', timestamp '2000-01-30 16:00'),
 (timestamp '2000-02-01 14:00', date '2000-01-02', date '2000-01-11', date '2000-01-18', timestamp '2000-01-31 14:00'),
 (timestamp '2000-03-20 09:15', date '2000-02-19', date '2000-02-28', date '2000-03-06', timestamp '2000-03-19 09:15'),
 (timestamp '2001-01-15 12:00', date '2001-01-01', null::date, date '2001-01-14', timestamp '2001-01-15 09:00')
), calc AS (
 SELECT *, extract(month FROM race_start)=1 AND extract(day FROM race_start)<=15 AS early,
 greatest(date_trunc('year',race_start)::date,race_start::date-30) AS opens,
 greatest(date_trunc('year',race_start)::date,race_start::date-
   CASE WHEN extract(month FROM race_start)=1 AND extract(day FROM race_start)<=15 THEN 1 ELSE 14 END) AS final_day,
 race_start - CASE WHEN extract(month FROM race_start)=1 AND extract(day FROM race_start)<=15
   THEN interval '3 hours' ELSE interval '24 hours' END AS locks
 FROM sample
), policy AS (
 SELECT *, CASE WHEN NOT early AND race_start::date-21>opens AND race_start::date-21<final_day
 THEN race_start::date-21 END AS preliminary FROM calc
)
SELECT race_start, opens, preliminary, final_day, locks,
 (opens=expected_open AND preliminary IS NOT DISTINCT FROM expected_preliminary AND final_day=expected_final AND locks=expected_lock) AS passed
FROM policy ORDER BY race_start;

WITH sample(capacity, applicants, expected_retained, expected_rejected) AS (VALUES
 (12,20,13,7),(20,30,22,8),(4,7,4,3),(12,8,8,0),(12,14,13,1))
SELECT *, least(applicants,capacity+capacity/10)=expected_retained
 AND greatest(0,applicants-capacity-capacity/10)=expected_rejected AS passed
FROM sample;

-- Audit only: re-run before rollout with ordinary club-race eligibility filter.
WITH g AS (SELECT public.get_current_game_date_date() today)
SELECT g.today,
 count(*) FILTER(WHERE r.start_date::date-14<=g.today) AS new_final_cutoff_already_due,
 count(*) FILTER(WHERE r.start_date::date-14>g.today AND r.start_date::date-21<=g.today) AS preliminary_already_due_final_future,
 count(*) FILTER(WHERE r.start_date::date-21>g.today) AS full_schedule_possible
FROM public.races r JOIN public.race_entry_rules er ON er.race_id=r.id CROSS JOIN g
WHERE r.status='scheduled' AND er.applications_status='open' AND r.start_date::date>=g.today
 AND (extract(month FROM r.start_date)<>1 OR extract(day FROM r.start_date)>15)
 AND extract(year FROM r.start_date)=extract(year FROM g.today)
GROUP BY g.today;
