\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE public.training_camp_bookings(id uuid PRIMARY KEY,start_date date,end_date date,status text);
CREATE TABLE public.training_camp_participants(booking_id uuid,rider_id uuid);
CREATE TABLE public.rider_daily_activity(rider_id uuid,source_id uuid,activity_date date,source text,participated boolean,metadata jsonb);
CREATE TABLE public.training_camp_daily_reports(booking_id uuid,report_date date,day_index integer,weather_state text,session_completed boolean,participants_count integer,completed_count integer,missed_count integer,summary_text text,payload jsonb,UNIQUE(booking_id,report_date));
CREATE FUNCTION public.get_current_game_date_date() RETURNS date LANGUAGE sql AS $$ SELECT DATE '2000-02-10' $$;
CREATE FUNCTION public.test_legacy_trigger() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'Legacy trigger executed'; END $$;
CREATE TRIGGER trg_sync_training_camp_activity_from_report AFTER INSERT ON public.training_camp_daily_reports FOR EACH ROW EXECUTE FUNCTION public.test_legacy_trigger();
\ir trigger_candidate.sql
\ir report_candidate.sql
DO $$
DECLARE b uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); before_rows jsonb;
BEGIN
 INSERT INTO public.training_camp_bookings VALUES(b,'2000-02-08','2000-02-09','completed');
 INSERT INTO public.training_camp_participants VALUES(b,r);
 INSERT INTO public.rider_daily_activity VALUES(r,NULL,'2000-02-08','training_camp',true,jsonb_build_object('booking_id',b,'weather_state','good','development_value_base',0.08));
 SELECT jsonb_agg(to_jsonb(a)) INTO before_rows FROM public.rider_daily_activity a;
 IF NOT private.training_camp_report_from_activity_v1(b,'2000-02-08') THEN RAISE EXCEPTION 'Report missing'; END IF;
 IF private.training_camp_report_from_activity_v1(b,'2000-02-08') THEN RAISE EXCEPTION 'Duplicate'; END IF;
 IF private.training_camp_report_from_activity_v1(b,'2000-02-09') THEN RAISE EXCEPTION 'Incomplete data accepted'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.training_camp_daily_reports WHERE booking_id=b AND completed_count=1 AND missed_count=0 AND weather_state='good') THEN RAISE EXCEPTION 'Wrong report metrics'; END IF;
 IF before_rows IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(a)) FROM public.rider_daily_activity a) THEN RAISE EXCEPTION 'Activity changed'; END IF;
 RAISE NOTICE 'PASS: report generation, duplicate guard, incomplete data guard, metrics, activity preservation';
END $$;
ROLLBACK;
