-- Review only. Call after authoritative producer succeeds, within daily tick.
CREATE OR REPLACE FUNCTION private.training_camp_daily_lifecycle_v1()
RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE t uuid; f date; d date:=public.get_current_game_date_date(); w date; camp_row record;
BEGIN
 SELECT h.timeline_id,h.first_day INTO STRICT t,f
 FROM private.development_v29_handoff h JOIN public.season_transition_control_v1 c USING(timeline_id) WHERE c.id;
 UPDATE public.training_camp_bookings SET status='active'
 WHERE status='planned' AND start_date>=f AND d BETWEEN start_date AND end_date;
 w:=private.training_camp_v29_watermark_v1(t,f,d);
 IF w IS NULL OR w<f THEN RETURN; END IF;
 FOR camp_row IN SELECT id,start_date,end_date FROM public.training_camp_bookings
 WHERE status IN ('planned','active') AND start_date>=f AND start_date<=w
 LOOP
   PERFORM private.training_camp_report_from_activity_v1(camp_row.id,x::date)
   FROM generate_series(camp_row.start_date::timestamp,least(camp_row.end_date,w)::timestamp,interval '1 day') x
   WHERE NOT EXISTS(SELECT 1 FROM public.training_camp_daily_reports r WHERE r.booking_id=camp_row.id AND r.report_date=x::date);
 END LOOP;
 -- Do not use the unrestricted lifecycle helper for pre-handoff camps.

 UPDATE public.training_camp_bookings b SET status='completed'
 WHERE status IN ('planned','active') AND start_date>=f AND end_date<=w
 AND NOT EXISTS(SELECT 1 FROM generate_series(b.start_date::timestamp,b.end_date::timestamp,interval '1 day') x
 WHERE NOT EXISTS(SELECT 1 FROM public.training_camp_daily_reports r WHERE r.booking_id=b.id AND r.report_date=x::date));
END $$;
REVOKE ALL ON FUNCTION private.training_camp_daily_lifecycle_v1() FROM PUBLIC;
-- Pending: real schema integration, cross-handoff bookings, external writer audit,
-- booking identity verification, and daily tick wiring. Not a production migration.
