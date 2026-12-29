-- Review only. Do not deploy before integration and permission tests.
CREATE OR REPLACE FUNCTION private.training_camp_report_from_activity_v1(p_booking uuid,p_day date)
RETURNS boolean LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE b public.training_camp_bookings%ROWTYPE; n integer; done integer; missed integer; w text;
BEGIN
 SELECT * INTO b FROM public.training_camp_bookings WHERE id=p_booking FOR UPDATE;
 IF NOT FOUND OR b.status='cancelled' OR p_day IS NULL OR p_day NOT BETWEEN b.start_date AND b.end_date OR p_day>=public.get_current_game_date_date() THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM public.training_camp_daily_reports WHERE booking_id=p_booking AND report_date=p_day) THEN RETURN false; END IF;
 SELECT count(*),count(*) FILTER(WHERE a.participated),count(*) FILTER(WHERE NOT a.participated),
 CASE WHEN count(DISTINCT a.metadata->>'weather_state')=1 THEN min(a.metadata->>'weather_state') ELSE 'unavailable' END
 INTO n,done,missed,w
 FROM public.rider_daily_activity a
 WHERE a.source='training_camp' AND a.metadata->>'booking_id'=p_booking::text AND a.activity_date=p_day
 AND EXISTS(SELECT 1 FROM public.training_camp_participants p WHERE p.booking_id=p_booking AND p.rider_id=a.rider_id);
 IF n=0 OR n<>done+missed OR n<>(SELECT count(*) FROM public.training_camp_participants WHERE booking_id=p_booking) THEN RETURN false; END IF;
 IF w IS NULL OR w NOT IN ('ideal','good','mixed','poor','unavailable') THEN w:='unavailable'; END IF;
 INSERT INTO public.training_camp_daily_reports(booking_id,report_date,day_index,weather_state,session_completed,participants_count,completed_count,missed_count,summary_text,payload)
 VALUES(p_booking,p_day,p_day-b.start_date+1,w,true,n,done,missed,'Report reconstructed from recorded training activities.',jsonb_build_object('activity_read_only_v1',true));
 RETURN true;
END $$;
REVOKE ALL ON FUNCTION private.training_camp_report_from_activity_v1(uuid,date) FROM PUBLIC;
-- Trigger bypass must be restricted to trusted callers; marker alone is not authorization.
-- This candidate MUST NOT be executed until the trigger protection is implemented.
