-- Atomic season-wide completion marker; no recalculation after successful payment.
CREATE TABLE IF NOT EXISTS private.team_annual_funding_completion_v1 (
 target_season integer PRIMARY KEY CHECK(target_season>=2),
 source_season integer NOT NULL CHECK(source_season=target_season-1),
 timeline_id uuid NOT NULL,
 paid_cash bigint NOT NULL CHECK(paid_cash>=0),
 paid_transactions integer NOT NULL CHECK(paid_transactions>=0),
 completed_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON private.team_annual_funding_completion_v1 FROM PUBLIC,anon,authenticated;
-- Review only. Uses the verified finance ledger schema. Not a production migration.
CREATE OR REPLACE FUNCTION private.apply_team_annual_funding_v1(p_source_season integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 target integer := p_source_season+1;
 r record; a record; item record;
 treasury uuid; account uuid; tx uuid; ref uuid;
 paid bigint:=0; count_paid integer:=0;
 timeline uuid;
 transition_id uuid;
BEGIN
 IF p_source_season IS NULL OR p_source_season<1 OR public.get_current_season_number() IS DISTINCT FROM target THEN
   RAISE EXCEPTION 'Invalid annual funding season';
 END IF;
 PERFORM pg_advisory_xact_lock(360,target);
 SELECT timeline_id INTO STRICT timeline FROM public.season_transition_control_v1 WHERE id=true;
 IF NOT EXISTS (
   SELECT 1 FROM public.season_transition_runs_v1 tr
   WHERE tr.timeline_id=timeline AND tr.source_season=p_source_season
     AND tr.target_season=target AND tr.status='completed'
 ) THEN RAISE EXCEPTION 'Completed current-timeline transition required'; END IF;
 IF EXISTS (SELECT 1 FROM private.team_annual_funding_completion_v1 m WHERE m.target_season=target) THEN
   RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',0,'new_cash',0,'already_completed',true);
 END IF;
 SELECT id INTO STRICT transition_id FROM public.season_transition_runs_v1 WHERE timeline_id=timeline AND source_season=p_source_season AND target_season=target AND status='completed';
 SELECT id INTO STRICT treasury FROM finance.accounts
 WHERE system_code='TREASURY' AND currency='CASH' AND kind='main';
 FOR r IN
   SELECT s.club_id,s.club_tier source_tier,c.club_tier::text target_tier,s.final_position, s.division source_division, s.tier3_division source_tier3_division
   FROM public.team_ranking_season_snapshots s
   JOIN public.clubs c ON c.id=s.club_id
   WHERE s.season_number=p_source_season AND c.deleted_at IS NULL
     AND c.is_active AND c.club_type='main' AND c.tier3_division IS DISTINCT FROM 'ai_pool'
   ORDER BY s.club_id
 LOOP
   IF r.source_division='ai_pool' OR r.source_tier3_division='ai_pool' OR (r.source_tier<>r.target_tier AND NOT EXISTS (
     SELECT 1 FROM public.competition_transition_movements_v1 m WHERE m.transition_run_id=transition_id AND m.club_id=r.club_id AND m.source_season=p_source_season AND m.target_season=target AND m.phase='sporting' AND m.movement_type IN ('direct_promotion','playoff_promotion') AND m.source_tier=r.source_tier AND m.target_tier=r.target_tier
   )) THEN
     SELECT x.base_funding,0::bigint position_bonus,0::bigint promotion_reward INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.target_tier,r.target_tier,1) x;
   ELSE
     SELECT * INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.source_tier,r.target_tier,r.final_position);
   END IF;
   INSERT INTO finance.accounts(club_id,currency,kind)
   VALUES(r.club_id,'CASH','main') ON CONFLICT(club_id,currency,kind) DO NOTHING;
   SELECT id INTO STRICT account FROM finance.accounts
   WHERE club_id=r.club_id AND currency='CASH' AND kind='main';
   FOR item IN
     SELECT * FROM (VALUES
       ('team_annual_funding',a.base_funding,'Team Annual Funding'),
       ('annual_position_bonus',a.position_bonus,'Annual Position Bonus'),
       ('annual_promotion_reward',a.promotion_reward,'Promotion Reward')
     ) x(kind,amount,label) WHERE amount>0
   LOOP
     ref:=md5('annual-funding:'||target::text)::uuid;
     IF EXISTS(SELECT 1 FROM finance.event_locks l
       WHERE l.event_type=item.kind AND l.club_id=r.club_id AND l.ref_id=ref) THEN CONTINUE; END IF;
     INSERT INTO finance.transactions(type,metadata,idempotency_key)
     VALUES(item.kind,jsonb_build_object(
       'club_id',r.club_id,'source_season',p_source_season,'target_season',target,
       'source_tier',r.source_tier,'target_tier',r.target_tier,
       'final_position',r.final_position,'amount',item.amount,'label',item.label,
       'funding_policy_version','annual_funding_v1'
     ),item.kind||':'||target||':'||r.club_id)
     RETURNING id INTO tx;
     INSERT INTO finance.event_locks(event_type,club_id,ref_id,transaction_id)
     VALUES(item.kind,r.club_id,ref,tx);
     INSERT INTO finance.entries(transaction_id,account_id,amount,memo)
     VALUES(tx,treasury,-item.amount,item.label),(tx,account,item.amount,item.label);
     paid:=paid+item.amount; count_paid:=count_paid+1;
   END LOOP;
 END LOOP;
 INSERT INTO private.team_annual_funding_completion_v1(target_season,source_season,timeline_id,paid_cash,paid_transactions)
 VALUES(target,p_source_season,timeline,paid,count_paid);
 RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',count_paid,'new_cash',paid);
END;
$$;
REVOKE ALL ON FUNCTION private.apply_team_annual_funding_v1(integer) FROM PUBLIC,anon,authenticated;
