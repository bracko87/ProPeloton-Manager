\set ON_ERROR_STOP on
DO $$ DECLARE cid uuid; BEGIN
IF current_database() <> 'guest_tier_concurrency_test' THEN RAISE EXCEPTION 'Wrong database'; END IF;
SELECT id INTO STRICT cid FROM public.clubs WHERE owner_user_id='10000000-0000-4000-8000-000000000001' AND club_tier='worldteam' AND cash_balance=2500000;
IF (SELECT count(*) FROM private.saturn_converted_team_placements_v1 WHERE club_id=cid)<>1 OR (SELECT count(*) FROM private.saturn_converted_team_benefit_receipts_v1 WHERE club_id=cid AND status='applied')<>1 OR (SELECT count(*) FROM private.saturn_converted_promotion_alignment_v1 WHERE club_id=cid)<>1 THEN RAISE EXCEPTION 'Duplicate or missing receipt'; END IF;
IF (SELECT count(*) FROM public.club_sponsor_offers WHERE club_id=cid AND status='offered')<>28 THEN RAISE EXCEPTION 'Sponsor count mismatch'; END IF;
IF (SELECT count(*) FROM public.rider_contracts WHERE club_id=cid AND status='active')<>10 THEN RAISE EXCEPTION 'Contract count mismatch'; END IF;
IF (SELECT count(*) FROM finance.entries e JOIN finance.accounts a ON a.id=e.account_id JOIN finance.transactions t ON t.id=e.transaction_id WHERE a.club_id=cid AND e.amount=2000000 AND t.type='new_club_bonus')<>1 THEN RAISE EXCEPTION 'Funding count mismatch'; END IF;
RAISE NOTICE 'PASS: concurrent conversion final state';
END $$;
