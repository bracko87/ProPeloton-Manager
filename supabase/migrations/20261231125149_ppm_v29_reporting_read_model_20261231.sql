-- Private review only. One read-only replacement for two existing UI requests.
-- No data writes, worker/clock/cron changes, extra job, table or index.
BEGIN;
-- Guarded reporting-only release, not a worker or race release.
SET LOCAL lock_timeout='150ms';
SET LOCAL statement_timeout='3s';
DO $release_gate$
BEGIN
 IF ppm_global_background_private.race_imminent()
 OR EXISTS(SELECT 1 FROM public.race_stage_safe_calculation_v1 WHERE status='running' AND lease_token IS NOT NULL AND lease_expires_at>clock_timestamp())
 OR EXISTS(SELECT 1 FROM pg_stat_activity WHERE wait_event_type='Lock' AND pid<>pg_backend_pid())
 OR (SELECT count(*) FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending')>80
 OR EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending' AND scheduled_at<clock_timestamp()-interval '62 minutes')
 OR (EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='pending') AND NOT EXISTS(SELECT 1 FROM ppm_global_background_private.emergency_slots_v1 WHERE status='done' AND completed_at>clock_timestamp()-interval '4 minutes'))
 OR md5(pg_get_functiondef('public.premium_assert_manager_access_v1(uuid)'::regprocedure)) <> '06ba6f0d81553c051adec91590b3132e'
 THEN RAISE EXCEPTION 'Reporting release quiet-window or security guard failed'; END IF;
END $release_gate$;
DO $guard$
BEGIN
 IF to_regprocedure('public.premium_get_rider_development_report_v2(uuid)') IS NOT NULL THEN
  RAISE EXCEPTION 'Unexpected existing reporting endpoint';
 END IF;
 IF md5(pg_get_functiondef('public.premium_get_rider_skill_history_v1(uuid)'::regprocedure)) <> '2c679f9f5d68601428040ba7c0e11f30'
 OR md5(pg_get_functiondef('public.premium_get_rider_v29_weekly_report_v1(uuid)'::regprocedure)) <> '83fdb5a38b4e02786b6b4f50fc75500b'
 OR md5(pg_get_functiondef('private.development_v29_write_report(uuid,date,date,jsonb,jsonb)'::regprocedure)) <> '75747eb7d1d51fa9fdce0110c98d2b7b' THEN
  RAISE EXCEPTION 'Reporting source changed: re-review before installation';
 END IF;
END $guard$;
CREATE FUNCTION public.premium_get_rider_development_report_v2(p_club_id uuid)
RETURNS TABLE(
 rider_id uuid, development_8w integer, overall_delta_8w integer, weeks_recorded integer,
 first_snapshot_week date, last_snapshot_week date, rider_age integer,
 period_start date, period_end date, net_change integer, full_name text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $fn$
DECLARE
 v_club uuid;
 v_today date;
 v_timeline uuid;
 v_opened timestamptz;
 v_first date;
 v_completed_due date;
BEGIN
 v_club := public.premium_assert_manager_access_v1(p_club_id);
 v_today := public.get_current_game_date_date();
 SELECT t.timeline_id,t.opened_at,f.first_day,
        CASE WHEN b.completed THEN b.due_date ELSE b.due_date-7 END
 INTO v_timeline,v_opened,v_first,v_completed_due
 FROM public.season_transition_control_v1 c
 JOIN public.season_transition_timeline_history_v1 t
   ON t.timeline_id=c.timeline_id AND t.closed_at IS NULL
 LEFT JOIN private.development_v29_handoff f ON f.timeline_id=t.timeline_id
 LEFT JOIN private.development_v29_boundary_control b ON b.timeline_id=t.timeline_id
 WHERE c.id;
 IF v_timeline IS NULL OR v_opened IS NULL OR v_today IS NULL THEN
  RAISE EXCEPTION 'Active development timeline unavailable';
 END IF;
 RETURN QUERY
 WITH roster AS MATERIALIZED (
  SELECT cr.rider_id,r.first_name,r.last_name,r.birth_date
  FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id
  WHERE cr.club_id=v_club
 ), snapshots AS MATERIALIZED (
  SELECT rr.rider_id,s.week_start_date,s.recorded_at,
   s.sprint+s.climbing+s.time_trial+s.endurance+s.flat+s.recovery+s.resistance+s.race_iq+s.teamwork AS skill_total
  FROM roster rr
  JOIN LATERAL (
   SELECT x.* FROM public.rider_skill_weekly_snapshots x
   WHERE x.rider_id=rr.rider_id AND x.week_start_date BETWEEN v_today-56 AND v_today
     AND x.recorded_at>=v_opened AND x.recorded_at<=statement_timestamp()
     AND x.sprint+x.climbing+x.time_trial+x.endurance+x.flat+x.recovery+x.resistance+x.race_iq+x.teamwork IS NOT NULL
  ) s ON true
 ), span AS MATERIALIZED (
  SELECT s.rider_id,count(*)::integer AS cnt,
   min(s.week_start_date) AS first_week,max(s.week_start_date) AS last_week,
   (array_agg(s.recorded_at ORDER BY s.week_start_date ASC))[1] AS first_recorded,
   (array_agg(s.recorded_at ORDER BY s.week_start_date DESC))[1] AS last_recorded,
   (array_agg(s.skill_total ORDER BY s.week_start_date DESC))[1]-
   (array_agg(s.skill_total ORDER BY s.week_start_date ASC))[1] AS snapshot_net
  FROM snapshots s GROUP BY s.rider_id
 ), grouped AS MATERIALIZED (
  SELECT rr.rider_id,coalesce(max(x.week_start_date) FILTER(WHERE x.attribute_code='__summary__'),min(x.week_start_date)) AS lo,x.week_end_date AS hi,max(x.processed_at) AS recorded,
   bool_or(x.attribute_code='__summary__') AS has_summary,
   max(x.source_summary->>'engine') FILTER(WHERE x.attribute_code='__summary__') AS engine,
   coalesce(bool_or(x.primary_source='compensation' OR x.source_summary->>'event'='one_time_compensation')
     FILTER(WHERE x.attribute_code='__summary__'),false) AS is_compensation,
   coalesce(max(x.total_net_change) FILTER(WHERE x.attribute_code='__summary__'),
     sum(x.delta_value) FILTER(WHERE x.attribute_code IN ('sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork')))::integer AS net,
   coalesce(max(x.overall_delta) FILTER(WHERE x.attribute_code='__summary__'),
     sum(x.delta_value) FILTER(WHERE x.attribute_code='overall'))::integer AS overall_net
  FROM roster rr
  JOIN LATERAL (
   SELECT z.* FROM public.rider_weekly_skill_changes z
   WHERE z.rider_id=rr.rider_id AND z.week_end_date BETWEEN v_today-56 AND v_today
     AND z.week_start_date>=v_today-56 AND z.week_start_date<=z.week_end_date
     AND z.week_end_date-z.week_start_date<=6
     AND z.processed_at>=v_opened AND z.processed_at<=statement_timestamp()
  ) x ON true
  GROUP BY rr.rider_id,x.week_end_date
 ), reports AS MATERIALIZED (
  SELECT g.*
  FROM grouped g
  WHERE
   -- Historical legacy/cutover records are authoritative evidence, not recreated.
   (v_first IS NULL OR g.hi<v_first)
   OR (
    -- For V2.9, never expose an uncommitted/incomplete period, even if an individual receipt exists.
    g.engine='v29' AND g.lo>=v_first AND g.hi+1<=v_today
    AND g.hi+1<=v_completed_due
    AND EXISTS (
      SELECT 1 FROM private.development_v29_settlement x
       WHERE x.timeline_id=v_timeline AND x.rider_id=g.rider_id AND x.settlement_date=g.hi+1
    )
   )
 ), uncaptured AS MATERIALIZED (
  -- A snapshot span already includes changes made inside it. Add only genuine
  -- report rows outside that span; a single snapshot contains no measurable delta.
  SELECT r.rider_id,r.net
  FROM reports r LEFT JOIN span s ON s.rider_id=r.rider_id
  WHERE r.net IS NOT NULL AND (
   coalesce(s.cnt,0)<2
   OR (r.hi<s.first_week AND r.recorded<=s.first_recorded)
   OR (r.hi>=s.last_week-1 AND r.recorded>s.last_recorded)
  )
 ), extra AS (
  SELECT u.rider_id,sum(u.net)::integer AS net,count(*)::integer AS recorded_periods
  FROM uncaptured u GROUP BY u.rider_id
 ), overall_history AS (
  -- Overall rating is NOT derived from skill sums. Use only actual signed
  -- overall deltas in the stored reports; null means there is no evidence.
  SELECT r.rider_id,sum(r.overall_net)::integer AS net
  FROM reports r WHERE r.overall_net IS NOT NULL GROUP BY r.rider_id
 ), latest AS (
  SELECT r.lo,r.hi FROM reports r
  WHERE r.has_summary AND NOT r.is_compensation AND r.hi<v_today
   AND r.net IS NOT NULL
  ORDER BY r.hi DESC,r.lo DESC LIMIT 1
 )
 SELECT rr.rider_id,
  CASE WHEN coalesce(s.cnt,0)>=2 OR e.recorded_periods>0
    THEN coalesce(CASE WHEN s.cnt>=2 THEN s.snapshot_net END,0)+coalesce(e.net,0)
    ELSE NULL::integer END,
  oh.net,
  greatest(coalesce(s.cnt,0)-1,0)+coalesce(e.recorded_periods,0),
  s.first_week,s.last_week,extract(year FROM age(v_today,rr.birth_date))::integer,
  l.lo,l.hi,w.net,concat_ws(' ',rr.first_name,rr.last_name)
 FROM roster rr
 LEFT JOIN span s ON s.rider_id=rr.rider_id
 LEFT JOIN extra e ON e.rider_id=rr.rider_id
 LEFT JOIN overall_history oh ON oh.rider_id=rr.rider_id
 LEFT JOIN latest l ON true
 LEFT JOIN reports w ON w.rider_id=rr.rider_id AND w.lo=l.lo AND w.hi=l.hi AND w.has_summary
 ORDER BY rr.rider_id;
END $fn$;
REVOKE ALL ON FUNCTION public.premium_get_rider_development_report_v2(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.premium_get_rider_development_report_v2(uuid) TO authenticated, service_role;
COMMENT ON FUNCTION public.premium_get_rider_development_report_v2(uuid) IS
 'Premium owner/member-gated read-only current-roster reporting. Reuses stored snapshots, historical reports and committed V2.9 receipts. Inclusive latest report dates. Null is unknown, not zero. No job or credit calculation.';
COMMIT;
