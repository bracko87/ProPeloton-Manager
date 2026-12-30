\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
-- Run only against a disposable database with no existing public.training_camp_bookings.
CREATE TABLE public.training_camp_bookings(id integer PRIMARY KEY,start_date date,end_date date,status text);
\ir lifecycle_candidate.sql
INSERT INTO public.training_camp_bookings VALUES
(1,'2000-02-01','2000-02-07','planned'),
(2,'2000-02-08','2000-02-10','planned'),
(3,'2000-02-09','2000-02-12','planned'),
(4,'2000-02-01','2000-02-07','cancelled'),
(5,'2000-02-01','2000-02-07','completed'),
(6,'2000-02-07','2000-02-08','active');
DO $$
BEGIN
 IF private.training_camp_reconcile_lifecycle_v1('2000-02-08','2000-02-06') <> 1 THEN RAISE EXCEPTION 'Activation or watermark failed'; END IF;
 IF (SELECT status FROM public.training_camp_bookings WHERE id=1) <> 'planned' THEN RAISE EXCEPTION 'Premature closure'; END IF;
 IF private.training_camp_reconcile_lifecycle_v1('2000-02-08','2000-02-07') <> 1 THEN RAISE EXCEPTION 'Completion failed'; END IF;
 IF private.training_camp_reconcile_lifecycle_v1('2000-02-08','2000-02-07') <> 0 THEN RAISE EXCEPTION 'Not idempotent'; END IF;
 IF (SELECT array_agg(status ORDER BY id) FROM public.training_camp_bookings) <> ARRAY['completed','active','planned','cancelled','completed','active'] THEN RAISE EXCEPTION 'Unexpected state'; END IF;
 IF private.training_camp_reconcile_lifecycle_v1('2000-02-09','2000-02-08') <> 2 THEN RAISE EXCEPTION 'Next day transition failed'; END IF;
 BEGIN
 PERFORM private.training_camp_reconcile_lifecycle_v1('2000-02-09','2000-02-09');
 RAISE EXCEPTION 'Invalid date accepted';
 EXCEPTION WHEN raise_exception THEN
 IF SQLERRM <> 'Invalid camp lifecycle dates' THEN RAISE; END IF;
 END;
 RAISE NOTICE 'PASS: activation, completion, watermark, cancellation, future booking, idempotency, invalid dates';
END $$;
ROLLBACK;
