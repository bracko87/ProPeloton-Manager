\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE public.training_camp_bookings(id uuid PRIMARY KEY,start_date date,end_date date,status text);
CREATE TABLE public.training_camp_participants(booking_id uuid,rider_id uuid);
CREATE TABLE public.rider_daily_activity(rider_id uuid,source_id uuid,activity_date date,source text,participated boolean,metadata jsonb);
CREATE TABLE public.training_camp_daily_reports(booking_id uuid,report_date date,day_index integer,weather_state text,session_completed boolean,participants_count integer,completed_count integer,missed_count integer,summary_text text,payload jsonb,UNIQUE(booking_id,report_date));
CREATE TABLE private.development_v29_training_receipt(timeline_id uuid,game_day date,completed_at timestamptz);
CREATE TABLE private.development_v29_handoff(timeline_id uuid,first_day date);
CREATE TABLE public.season_transition_control_v1(id boolean,timeline_id uuid);
CREATE FUNCTION public.get_current_game_date_date() RETURNS date LANGUAGE sql AS $$ SELECT DATE '2000-02-12' $$;
\ir receipt_watermark_candidate.sql
\ir report_candidate.sql
\ir integration_candidate.sql
DO $$
DECLARE t uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); snapshot jsonb;
BEGIN
 INSERT INTO private.development_v29_handoff VALUES(t,'2000-02-09');
 INSERT INTO public.season_transition_control_v1 VALUES(true,t);
 INSERT INTO public.training_camp_bookings VALUES(b,'2000-02-09','2000-02-11','active');
 INSERT INTO public.training_camp_participants VALUES(b,r);
 INSERT INTO public.rider_daily_activity SELECT r,NULL,x::date,'training_camp',true,jsonb_build_object('booking_id',b,'weather_state','good') FROM generate_series(timestamp '2000-02-09',timestamp '2000-02-11',interval '1 day') x;
 SELECT jsonb_agg(to_jsonb(a) ORDER BY activity_date) INTO snapshot FROM public.rider_daily_activity a;
 INSERT INTO private.development_v29_training_receipt VALUES(t,'2000-02-09',now()),(t,'2000-02-11',now());
 PERFORM private.training_camp_daily_lifecycle_v1();
 IF (SELECT status FROM public.training_camp_bookings WHERE id=b)<>'active' OR (SELECT count(*) FROM public.training_camp_daily_reports)<>1 THEN RAISE EXCEPTION 'Receipt gap guard failed'; END IF;
 INSERT INTO private.development_v29_training_receipt VALUES(t,'2000-02-10',now());
 PERFORM private.training_camp_daily_lifecycle_v1();
 PERFORM private.training_camp_daily_lifecycle_v1();
 IF (SELECT status FROM public.training_camp_bookings WHERE id=b)<>'completed' OR (SELECT count(*) FROM public.training_camp_daily_reports)<>3 THEN RAISE EXCEPTION 'Completion or idempotency failed'; END IF;
 IF snapshot IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(a) ORDER BY activity_date) FROM public.rider_daily_activity a) THEN RAISE EXCEPTION 'Activity changed'; END IF;
 RAISE NOTICE 'PASS: integrated receipt gap, report generation, completion, idempotency, activity preservation';
END $$;
ROLLBACK;
