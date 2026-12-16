-- Read-only fixture of exact status expression. No function installation or live race changes.
WITH timeline AS (
 SELECT '{"application_open_game_at":"2000-01-31 00:00:00","application_close_game_at":"2000-02-01 00:00:00","stage1_start_game_at":"2000-02-15 14:00:00"}'::jsonb p_timeline,
 '{}'::jsonb p_race_metadata,date '2000-02-15' p_end,'not_open'::text p_existing
), fixture(name,p_now,expected_status) AS (VALUES
 ('before Jan 31',timestamp '2000-01-30 23:59:59','not_open'),
 ('Jan 31 opening',timestamp '2000-01-31 00:00:00','open'),
 ('Jan 31 evening',timestamp '2000-01-31 23:59:59','open'),
 ('Feb 1 closure',timestamp '2000-02-01 00:00:00','closed'),
 ('before race starts',timestamp '2000-02-15 13:59:59','closed'),
 ('exact race start',timestamp '2000-02-15 14:00:00','race_active'),
 ('after race day',timestamp '2000-02-16 00:00:00','race_finished'),
 ('missing clock',NULL::timestamp,'not_open')
), checks AS (SELECT name,expected_status,(CASE
   WHEN p_now IS NULL OR p_timeline->>'application_open_game_at' IS NULL OR p_timeline->>'application_close_game_at' IS NULL OR p_timeline->>'stage1_start_game_at' IS NULL THEN p_existing
   WHEN p_now::date>p_end THEN 'race_finished'
   WHEN p_now>=(p_timeline->>'stage1_start_game_at')::timestamp THEN 'race_active'
   WHEN coalesce(p_race_metadata->>'team_list_announcement_finalized','false') IN ('true','1','yes') THEN 'closed'
   WHEN p_now<(p_timeline->>'application_open_game_at')::timestamp THEN 'not_open'
   WHEN p_now<(p_timeline->>'application_close_game_at')::timestamp THEN 'open'
   ELSE 'closed' END) actual_status FROM fixture CROSS JOIN timeline)
SELECT *,actual_status IS NOT DISTINCT FROM expected_status AS passed FROM checks;
