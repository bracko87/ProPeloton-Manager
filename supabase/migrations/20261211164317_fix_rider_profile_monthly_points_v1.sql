-- Fix the PL/pgSQL output-column ambiguity and read the complete history
-- from the canonical award and stage-point ledgers, not the five-race RPC.
-- Keep existing authentication, premium and club-family ownership checks.
CREATE OR REPLACE FUNCTION public.get_rider_last_12_month_points_v1(
  p_rider_id uuid, p_game_date date DEFAULT NULL::date
)
RETURNS TABLE(month_start date, month_label text, international_points integer,
              sprint_points integer, climb_points integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_main_club_id uuid;
  v_is_premium boolean;
  v_game_date date := coalesce(p_game_date, public.get_current_game_date_date(), current_date);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT coalesce(status_row.is_premium, false)
  INTO v_is_premium
  FROM public.get_my_premium_status() status_row
  LIMIT 1;

  IF v_is_premium IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Premium membership required';
  END IF;

  v_main_club_id := public.get_current_main_club_id();
  IF NOT EXISTS (
    SELECT 1 FROM public.club_roster cr
    WHERE cr.rider_id = p_rider_id
      AND cr.club_id IN (
        SELECT family.club_id FROM public.get_club_family_ids(v_main_club_id) family
      )
  ) THEN
    RAISE EXCEPTION 'Point history is available only for owned riders';
  END IF;

  RETURN QUERY
  WITH month_axis AS (
    SELECT generate_series(
      date_trunc('month', v_game_date)::date - interval '11 months',
      date_trunc('month', v_game_date)::date, interval '1 month'
    )::date AS bucket_start
  ),
  ranking_totals AS (
    SELECT a.race_id, coalesce(sum(a.rider_points), 0)::bigint AS ranking_total
    FROM public.race_ranking_point_awards a
    WHERE a.rider_id = p_rider_id
    GROUP BY a.race_id
  ),
  classification_totals AS (
    SELECT pr.race_id,
      coalesce(sum(pr.points_awarded) FILTER (
        WHERE upper(trim(pd.point_type)) IN ('FINISH','INTERMEDIATE_SPRINT','BONUS_SPRINT','SPRINT')
      ), 0)::bigint AS sprint_total,
      coalesce(sum(pr.points_awarded) FILTER (
        WHERE upper(trim(pd.point_type)) IN ('KOM','MOUNTAIN','MOUNTAIN_SPRINT','CLIMB')
      ), 0)::bigint AS climb_total
    FROM public.race_stage_point_results pr
    JOIN public.race_stage_points pd ON pd.id = pr.point_id AND pd.stage_id = pr.stage_id
    JOIN public.race_stages rs ON rs.id = pr.stage_id AND rs.race_id = pr.race_id
    WHERE pr.rider_id = p_rider_id
    GROUP BY pr.race_id
  ),
  candidate_races AS (
    SELECT rt.race_id FROM ranking_totals rt
    UNION
    SELECT ct.race_id FROM classification_totals ct
  ),
  dated_totals AS (
    SELECT coalesce(r.end_date::date, sd.last_stage_date, r.start_date::date) AS result_date,
      coalesce(rt.ranking_total, 0) AS ranking_total,
      coalesce(ct.sprint_total, 0) AS sprint_total,
      coalesce(ct.climb_total, 0) AS climb_total
    FROM candidate_races c
    JOIN public.races r ON r.id = c.race_id
    LEFT JOIN ranking_totals rt ON rt.race_id = c.race_id
    LEFT JOIN classification_totals ct ON ct.race_id = c.race_id
    LEFT JOIN LATERAL (
      SELECT max(s.stage_date)::date AS last_stage_date
      FROM public.race_stages s WHERE s.race_id = r.id
    ) sd ON true
    WHERE r.status::text IN ('completed','archived','finished','race_finished')
  ),
  grouped AS (
    SELECT date_trunc('month', dt.result_date)::date AS bucket_start,
      sum(dt.ranking_total)::integer AS ranking_total,
      sum(dt.sprint_total)::integer AS sprint_total,
      sum(dt.climb_total)::integer AS climb_total
    FROM dated_totals dt
    WHERE dt.result_date >= date_trunc('month', v_game_date)::date - interval '11 months'
      AND dt.result_date <= v_game_date
    GROUP BY 1
  )
  SELECT axis.bucket_start, to_char(axis.bucket_start, 'Mon YY'),
    coalesce(g.ranking_total, 0), coalesce(g.sprint_total, 0), coalesce(g.climb_total, 0)
  FROM month_axis axis
  LEFT JOIN grouped g ON g.bucket_start = axis.bucket_start
  ORDER BY axis.bucket_start;
END;
$function$;
