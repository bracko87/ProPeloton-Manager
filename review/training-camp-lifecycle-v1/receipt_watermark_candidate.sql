-- Review only. NULL means no verified contiguous V29 day.
CREATE OR REPLACE FUNCTION private.training_camp_v29_watermark_v1(p_timeline uuid,p_first_day date,p_game_date date)
RETURNS date LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT CASE WHEN p_first_day IS NULL OR p_game_date <= p_first_day THEN NULL
 ELSE COALESCE(
   (SELECT min(d::date)-1 FROM generate_series(p_first_day::timestamp,(p_game_date-1)::timestamp,interval '1 day') d
    WHERE NOT EXISTS (SELECT 1 FROM private.development_v29_training_receipt r WHERE r.timeline_id=p_timeline AND r.game_day=d::date AND r.completed_at IS NOT NULL)),
   p_game_date-1)
 END
$$;
REVOKE ALL ON FUNCTION private.training_camp_v29_watermark_v1(uuid,date,date) FROM PUBLIC;
-- A result earlier than first_day is not evidence of pre-handoff processing.
-- Caller must separately validate legacy dates and current timeline.
-- Do not deploy independently.
