\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE public.training_camp_bookings(id uuid PRIMARY KEY,start_date date,end_date date,status text);
CREATE TABLE private.development_v29_training_receipt(timeline_id uuid,game_day date,completed_at timestamptz);
CREATE TABLE private.development_v29_handoff(timeline_id uuid,first_day date);
CREATE TABLE public.season_transition_control_v1(id boolean,timeline_id uuid);
CREATE TABLE public.test_order(seq serial,step text);
CREATE FUNCTION public.get_current_game_date_date() RETURNS date LANGUAGE sql AS $$ SELECT DATE '2000-02-09' $$;
CREATE FUNCTION private.development_v29_produce_training_day() RETURNS void LANGUAGE plpgsql AS $$ BEGIN INSERT INTO public.test_order(step) VALUES('producer'); END $$;
CREATE FUNCTION public.process_daily_tick() RETURNS void LANGUAGE plpgsql AS $$ BEGIN PERFORM private.development_v29_produce_training_day(); INSERT INTO public.test_order(step) VALUES('later'); END $$;
CREATE TABLE public.training_camp_daily_reports(id uuid);
CREATE FUNCTION public.trg_sync_training_camp_activity_from_report() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END $$;
CREATE TRIGGER trg_sync_training_camp_activity_from_report AFTER INSERT ON public.training_camp_daily_reports FOR EACH ROW EXECUTE FUNCTION public.trg_sync_training_camp_activity_from_report();
CREATE TEMP TABLE original_tick AS SELECT pg_get_functiondef('public.process_daily_tick()'::regprocedure) AS definition;
-- REVIEW ONLY: not approved for production execution.

SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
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


-- Review only: install atomically with verified reporting producer.
-- All report writers must be audited before removing this trigger.
-- Keep season-transition protection and unique booking/date indexes intact.
DROP TRIGGER IF EXISTS trg_sync_training_camp_activity_from_report ON public.training_camp_daily_reports;
-- No report insert should mutate rider_daily_activity.
-- Existing explicit repair functions are not changed by this candidate.


-- Review only; execute in same transaction as candidate functions.
DO $$
DECLARE original text; patched text; anchor text:='PERFORM private.development_v29_produce_training_day();';
BEGIN
 SELECT pg_get_functiondef('public.process_daily_tick()'::regprocedure) INTO original;
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN
 RAISE EXCEPTION 'Unexpected daily tick definition; review required'; END IF;
 IF position('private.training_camp_daily_lifecycle_v1()' in original)>0 THEN RAISE EXCEPTION 'Already integrated'; END IF;
 patched:=replace(original,anchor,anchor||E'\n    PERFORM private.training_camp_daily_lifecycle_v1();');
 EXECUTE patched;
END $$;
-- Do not deploy until actual schema and scheduler transaction tests pass.


DO $$ BEGIN IF position('private.training_camp_daily_lifecycle_v1()' in pg_get_functiondef('public.process_daily_tick()'::regprocedure))=0 THEN RAISE EXCEPTION 'Installation missing'; END IF; IF EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.training_camp_daily_reports'::regclass AND tgname='trg_sync_training_camp_activity_from_report') THEN RAISE EXCEPTION 'Trigger not removed'; END IF; END $$;
-- Review only. Does not delete reports or reverse completed bookings.

SET LOCAL lock_timeout='2s';
SET LOCAL statement_timeout='15s';
DO $$
DECLARE original text; anchor text:=E'PERFORM private.development_v29_produce_training_day();\n    PERFORM private.training_camp_daily_lifecycle_v1();';
BEGIN
 SELECT pg_get_functiondef('public.process_daily_tick()'::regprocedure) INTO original;
 IF (length(original)-length(replace(original,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'Unexpected scheduler definition'; END IF;
 EXECUTE replace(original,anchor,'PERFORM private.development_v29_produce_training_day();');
END $$;
CREATE TRIGGER trg_sync_training_camp_activity_from_report AFTER INSERT ON public.training_camp_daily_reports FOR EACH ROW EXECUTE FUNCTION public.trg_sync_training_camp_activity_from_report();
DROP FUNCTION private.training_camp_daily_lifecycle_v1();
DROP FUNCTION private.training_camp_report_from_activity_v1(uuid,date);
DROP FUNCTION private.training_camp_v29_watermark_v1(uuid,date,date);

DO $$ BEGIN IF (SELECT definition FROM original_tick) IS DISTINCT FROM pg_get_functiondef('public.process_daily_tick()'::regprocedure) THEN RAISE EXCEPTION 'Scheduler not restored'; END IF; IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.training_camp_daily_reports'::regclass AND tgname='trg_sync_training_camp_activity_from_report') THEN RAISE EXCEPTION 'Trigger not restored'; END IF; IF to_regprocedure('private.training_camp_daily_lifecycle_v1()') IS NOT NULL THEN RAISE EXCEPTION 'Function not removed'; END IF; RAISE NOTICE 'PASS: assembled installation and rollback'; END $$;
ROLLBACK;
