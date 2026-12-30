-- Isolated temporary-table regression only. No production tables modified.
BEGIN;
CREATE TEMP TABLE award_identity_probe (
 race_id integer NOT NULL, stage_id integer, bucket_key text NOT NULL,
 rank integer NOT NULL, recipient_type text NOT NULL, team_id integer NOT NULL,
 rider_id integer, amount_cash bigint NOT NULL, status text NOT NULL,
 UNIQUE NULLS NOT DISTINCT (race_id,stage_id,bucket_key,rank,recipient_type,team_id,rider_id)
);
INSERT INTO award_identity_probe VALUES (1,1,'final_team',1,'team',1,NULL,100,'paid');
INSERT INTO award_identity_probe VALUES (1,1,'final_team',1,'team',1,NULL,200,'pending')
ON CONFLICT (race_id,stage_id,bucket_key,rank,recipient_type,team_id,rider_id)
DO UPDATE SET amount_cash=excluded.amount_cash WHERE award_identity_probe.status='pending';
DO $$ BEGIN
 IF (SELECT count(*) FROM award_identity_probe) <> 1 OR
    (SELECT amount_cash FROM award_identity_probe) <> 100 THEN
   RAISE EXCEPTION 'Paid team award identity regression';
 END IF;
END $$;
SELECT 'PASS: nullable team identity and paid amount preserved' AS result;
ROLLBACK;
