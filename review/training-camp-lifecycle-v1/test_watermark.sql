\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE private.development_v29_training_receipt(timeline_id uuid,game_day date,completed_at timestamptz);
\ir receipt_watermark_candidate.sql
DO $$
DECLARE t uuid:='00000000-0000-4000-8000-000000000001';
BEGIN
 IF private.training_camp_v29_watermark_v1(t,'2000-02-09','2000-02-09') IS NOT NULL THEN RAISE EXCEPTION 'Handoff boundary'; END IF;
 INSERT INTO private.development_v29_training_receipt VALUES(t,'2000-02-09',now()),(t,'2000-02-11',now());
 IF private.training_camp_v29_watermark_v1(t,'2000-02-09','2000-02-12') IS DISTINCT FROM DATE '2000-02-09' THEN RAISE EXCEPTION 'Gap not detected'; END IF;
 INSERT INTO private.development_v29_training_receipt VALUES(t,'2000-02-10',now());
 IF private.training_camp_v29_watermark_v1(t,'2000-02-09','2000-02-12') IS DISTINCT FROM DATE '2000-02-11' THEN RAISE EXCEPTION 'Contiguous receipt failed'; END IF;
 RAISE NOTICE 'PASS: handoff boundary, receipt gap, contiguous receipts';
END $$;
ROLLBACK;
