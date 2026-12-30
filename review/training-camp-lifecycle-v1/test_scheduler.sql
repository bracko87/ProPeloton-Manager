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
\ir receipt_watermark_candidate.sql
\ir integration_candidate.sql
\ir scheduler_candidate.sql
DO $$
DECLARE t uuid:=gen_random_uuid(); b uuid:=gen_random_uuid();
BEGIN
 INSERT INTO private.development_v29_handoff VALUES(t,'2000-02-09');
 INSERT INTO public.season_transition_control_v1 VALUES(true,t);
 INSERT INTO public.training_camp_bookings VALUES(b,'2000-02-09','2000-02-11','planned');
 PERFORM public.process_daily_tick();
 IF (SELECT status FROM public.training_camp_bookings WHERE id=b)<>'active' THEN RAISE EXCEPTION 'First-day activation failed'; END IF;
 IF (SELECT array_agg(step ORDER BY seq) FROM public.test_order) IS DISTINCT FROM ARRAY['producer','later'] THEN RAISE EXCEPTION 'Scheduler order failed'; END IF;
 RAISE NOTICE 'PASS: scheduler patch, first-day activation without receipt, existing tick steps preserved';
END $$;
ROLLBACK;
