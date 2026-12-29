-- Review candidate: lifecycle only. Run after successful daily activity processing.
-- No activity, fatigue, skill, finance or report writes.
CREATE OR REPLACE FUNCTION private.training_camp_reconcile_lifecycle_v1(p_game_date date, p_processed_through date)
RETURNS integer LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE n integer; m integer;
BEGIN
 IF p_game_date IS NULL OR p_processed_through IS NULL OR p_processed_through >= p_game_date THEN
   RAISE EXCEPTION 'Invalid camp lifecycle dates';
 END IF;
 UPDATE public.training_camp_bookings
 SET status='active'
 WHERE status='planned' AND p_game_date BETWEEN start_date AND end_date;
 GET DIAGNOSTICS n = ROW_COUNT;
 UPDATE public.training_camp_bookings
 SET status='completed'
 WHERE status IN ('planned','active') AND end_date <= p_processed_through AND end_date < p_game_date;
 GET DIAGNOSTICS m = ROW_COUNT;
 RETURN n+m;
END;
$$;
REVOKE ALL ON FUNCTION private.training_camp_reconcile_lifecycle_v1(date,date) FROM PUBLIC;
-- Caller must supply a verified contiguous processing watermark, not merely yesterday.
-- Do not wire into production until caller, timeline and report trigger tests pass.
