\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'ppm_annual_funding_e2e_test' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Wrong database'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs) THEN RAISE EXCEPTION 'Expected empty fixture database'; END IF;
END $$;
INSERT INTO public.season_transition_protected_tables_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.season_transition_protected_tables_v1,'[{"category":"infrastructure","table_name":"club_infrastructure","schema_name":"public"},{"category":"infrastructure","table_name":"club_infrastructure_asset_holdings","schema_name":"public"},{"category":"infrastructure","table_name":"club_infrastructure_asset_repair_jobs","schema_name":"public"},{"category":"infrastructure","table_name":"club_infrastructure_jobs","schema_name":"public"},{"category":"equipment","table_name":"club_equipment_default_setup","schema_name":"public"},{"category":"equipment","table_name":"club_equipment_inventory","schema_name":"public"},{"category":"equipment","table_name":"club_equipment_maintenance_jobs","schema_name":"public"},{"category":"equipment","table_name":"club_equipment_setup_presets","schema_name":"public"},{"category":"equipment","table_name":"club_equipment_vans","schema_name":"public"},{"category":"supplies","table_name":"club_race_supply_units","schema_name":"public"},{"category":"equipment","table_name":"equipment_premium_preferences","schema_name":"public"},{"category":"equipment","table_name":"equipment_setup_slot_unlocks","schema_name":"public"},{"category":"infrastructure","table_name":"infrastructure_asset_slot_unlocks","schema_name":"public"},{"category":"premium","table_name":"user_premium_subscriptions","schema_name":"public"},{"category":"premium","table_name":"premium_invoice_payments","schema_name":"public"},{"category":"premium","table_name":"premium_payment_failures","schema_name":"public"},{"category":"premium","table_name":"race_replay_coin_unlocks","schema_name":"public"},{"category":"advisory","table_name":"staff_advisory_access","schema_name":"public"},{"category":"advisory","table_name":"staff_advisory_purchases","schema_name":"public"},{"category":"advisory","table_name":"staff_advisory_reports","schema_name":"public"},{"category":"advisory","table_name":"staff_advisory_event_state","schema_name":"public"},{"category":"advisory","table_name":"staff_advisory_medical_case_state","schema_name":"public"},{"category":"training","table_name":"club_regular_training_automation","schema_name":"public"},{"category":"training","table_name":"club_regular_training_defaults","schema_name":"public"},{"category":"training","table_name":"rider_regular_training_daily_plans","schema_name":"public"},{"category":"training","table_name":"rider_regular_training_management","schema_name":"public"},{"category":"training","table_name":"rider_regular_training_plans","schema_name":"public"},{"category":"training","table_name":"training_camp_bookings","schema_name":"public"},{"category":"training","table_name":"training_camp_daily_reports","schema_name":"public"},{"category":"training","table_name":"training_camp_day_training_plans","schema_name":"public"},{"category":"training","table_name":"training_camp_notification_log","schema_name":"public"},{"category":"training","table_name":"training_camp_participants","schema_name":"public"},{"category":"training","table_name":"training_camp_staff_assignments","schema_name":"public"},{"category":"health","table_name":"rider_health_cases","schema_name":"public"},{"category":"race_history","table_name":"races","schema_name":"public"},{"category":"race_history","table_name":"race_stages","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_team_applications","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_team_entries","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_participant_teams","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_participant_riders","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_preparations","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_stage_plans","schema_name":"public"},{"category":"race_preseason_state","table_name":"race_stage_plan_management","schema_name":"public"},{"category":"race_history","table_name":"race_stage_results","schema_name":"public"},{"category":"race_history","table_name":"race_classification_standings","schema_name":"public"},{"category":"race_history","table_name":"race_prize_awards","schema_name":"public"},{"category":"race_history","table_name":"race_ranking_point_awards","schema_name":"public"},{"category":"race_history","table_name":"race_stage_report_events","schema_name":"public"},{"category":"race_history","table_name":"race_stage_point_results","schema_name":"public"},{"category":"race_history","table_name":"race_stage_incidents","schema_name":"public"},{"category":"race_history","table_name":"race_stage_simulation_runs","schema_name":"public"},{"category":"finance","table_name":"accounts","schema_name":"finance"},{"category":"finance","table_name":"account_balances","schema_name":"finance"},{"category":"finance","table_name":"transactions","schema_name":"finance"},{"category":"finance","table_name":"entries","schema_name":"finance"},{"category":"finance","table_name":"event_locks","schema_name":"finance"},{"category":"finance","table_name":"emergency_loans","schema_name":"finance"}]'::jsonb) ON CONFLICT DO NOTHING;
INSERT INTO public.season_transition_component_readiness_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.season_transition_component_readiness_v1,'[{"status":"ready","details":"Universal timeline/arming/boundary/failure framework installed and rollback-tested.","required":true,"updated_at":"2026-08-21T11:54:42.072065+00:00","component_key":"transition_framework","display_order":1},{"status":"ready","details":"Retirement finalization is terminal and idempotent: retired riders cannot rejoin rosters or hold active contracts; market state closes; full Season-1 rollback test passed.","required":true,"updated_at":"2026-08-21T12:01:19.226728+00:00","component_key":"retirements","display_order":3},{"status":"ready","details":"Rider contract source-of-truth repaired. Full rollback Season 1->2 test passed: 3028 expiries/free agents/roster removals, second pass zero-work, no payroll/roster/snapshot/retirement invariant failures.","required":true,"updated_at":"2026-08-21T13:30:24.832659+00:00","component_key":"rider_contracts","display_order":4},{"status":"ready","details":"Staff contract rollover installed and rollback-tested: 18 expiries -> 18 market candidate reactivations/creations, 4 continuing contracts preserved, retirees excluded, second pass zero-work.","required":true,"updated_at":"2026-08-21T13:33:52.708857+00:00","component_key":"staff_contracts","display_order":5},{"status":"ready","details":"AI roster transition rollback-tested: all AI main clubs reach configured tier target roster, >=8 selectable riders, Leader/Sprinter/Climber coverage, national-team country lock clean, valid target-season contracts, no retired/multi-roster/orphan-contract rows; second pass zero-work.","required":true,"updated_at":"2026-08-21T13:56:54.409673+00:00","component_key":"ai_rosters","display_order":6},{"status":"ready","details":"Explicit inactivity lifecycle rollback-tested. Only season_end_removal_pending/replace_with_ai_pool_team clubs are removed; current dry-run removed exactly 3 eligible clubs, preserved Season-1 snapshot history, released live riders/staff/contracts, cleared ownership, and curated AI structural balance restored league sizes. Second pass zero-work.","required":true,"updated_at":"2026-08-21T14:04:02.105886+00:00","component_key":"inactive_clubs","display_order":7},{"status":"ready","details":"Sponsor/naming-rights rollover rollback-tested at simulated Jan 1. 11 S1 contracts closed, source objectives terminalized, 4 technical benefits expired, 261 fresh S2 offers generated for 11 surviving player clubs, zero auto-signing, one active selection notification per club, and second pass zero-work.","required":true,"updated_at":"2026-08-21T14:18:30.943427+00:00","component_key":"sponsors","display_order":8},{"status":"ready","details":"Developing Team rollover is controlled and rollback-tested: independent season trigger removed; live auto-renew charges exactly 100 coins once with ledger idempotency; auto-renew OFF/deleted service expires without debit; expired access remains read-only but permits rider exit during valid windows; Jan/Apr/Jul/Oct notifications and age-24 enforcement are backend-wired; expired squads cannot register/prepare new races; U23 race eligibility is enforced by race date; canonical snapshot includes zero-activity U23 clubs; Continental promotion cap blocks/reallocates sporting promotion slots. Normal and synthetic rollback tests passed.","required":true,"updated_at":"2026-08-21T18:38:39.876667+00:00","component_key":"developing_team","display_order":9},{"status":"ready","details":"Canonical standings, final pyramid sporting movements, regional playoffs and AI-only structural balance installed and rollback-tested. Canonical snapshot now includes every live competition club including zero-activity Developing Teams (557 current S1 rows), preserving parity with live standings.","required":true,"updated_at":"2026-08-21T18:38:39.876667+00:00","component_key":"competition_transition","display_order":2},{"status":"ready","details":"Post-transition notification dispatcher rollback-tested and wired after completed transition. Season Started, sporting promotion/relegation, rider-contract expiry summaries, staff-contract expiry summaries are event-key idempotent; existing retirement/sponsor/developing notifications remain authoritative; season-start inbox sends once. Notification errors are recorded without rolling back successful sporting state.","required":true,"updated_at":"2026-08-21T19:22:56.552468+00:00","component_key":"notifications","display_order":13},{"status":"ready","details":"Canonical ranking/history rollover rollback-tested: 557-club Season-1 snapshot across 20 divisions; past winners derive only from final_position=1; first sync 20 inserts, second sync zero-work, deliberate divergence repaired; 2048 Season-1 ranking awards / 39275 points preserved; Season-2 awards and team/rider rankings remain empty.","required":true,"updated_at":"2026-08-21T19:07:37.253464+00:00","component_key":"rankings_history","display_order":11},{"status":"ready","details":"Finance/rewards rollback-certified: canonical WORLD rewards fixed; playoff bonuses derive only from sporting movement audit; 77 grants / 16.6M gross cash preview, 19 sporting playoff bonuses, 0 structural-fill bonuses, user wallet delta exact, non-recipients unchanged, loans unchanged, duplicate payout blocked. Rewards remain intentionally post-transition guarded apply.","required":true,"updated_at":"2026-08-21T19:12:55.670101+00:00","component_key":"finances_rewards","display_order":12},{"status":"ready","details":"Persistence certification passed: 57 protected tables/triggers present; forbidden writes blocked for rider continuous state/skills/identity, staff skills/identity, club permanent identity, infrastructure, equipment, supplies, premium, staff advisory, health, training, finance balances, loans and race history. Developing Team guarded renewal passed (100 coins exactly once; second pass zero; rollback restored production). AI roster transition passed under guard with zero protected-state violations and idempotent second pass. Generated rider columns display_name/overall excluded from BEFORE comparison because PostgreSQL computes them after BEFORE triggers; their source name/skill fields remain protected.","required":true,"updated_at":"2026-08-21T19:45:49.939415+00:00","component_key":"persistence_invariants","display_order":14},{"status":"ready","details":"Universal deterministic next-season calendar prepared and rollback-tested. 591 recurring races / 1626 stages / 1626 profiles / 1102 points / 74 TT rules. Legitimate pre-season applications, entries, participants and preparations are preserved; only target-season results/classifications/prizes/ranking awards/simulations hard-block rollover. Feb-29 clamped safely; archived rows excluded; second preparation zero-work.","required":true,"updated_at":"2026-08-21T19:18:12.269698+00:00","component_key":"race_calendar","display_order":10},{"status":"ready","details":"National Association / World Nations rollover is part of the canonical transition: source-season standings are snapshotted, season points restart at zero while all-time points persist, source coach/election/squad/call-up state is closed, and future host applications remain preserved.","required":true,"updated_at":"2026-10-06T09:42:42.936328+00:00","component_key":"national_associations_world_nations","display_order":16},{"status":"ready","details":"Youth Academy rollover is part of the canonical transition: final team standings are snapshotted, Season points restart from zero, World bottom four are relegated, Continental West/East champions promote directly, 2nd-4th from both divisions form the six-team playoff with the best two promoted, Regional champions promote, target memberships/budgets/calendar are rebuilt, and movement audit rows are stored.","required":true,"updated_at":"2026-10-06T09:42:42.936328+00:00","component_key":"youth_academy","display_order":15},{"status":"ready","details":"National Ranking / National Championship rollover is part of the canonical transition: source Championship history is preserved, target-season Championship editions are created after the race calendar, and the target season starts without frozen ranking snapshots, entries, duties, results or Championship bonus awards. The ranking remains a rolling performance window by design.","required":true,"updated_at":"2026-10-06T09:42:42.936328+00:00","component_key":"national_rankings_championships","display_order":17}]'::jsonb) ON CONFLICT DO NOTHING;
-- ===== policy.sql =====
-- Issue #360: isolated policy helper; not a deployment migration.
CREATE OR REPLACE FUNCTION public.calculate_team_annual_funding_v1(
 p_target_season integer, p_source_tier text, p_target_tier text, p_final_position integer
) RETURNS TABLE(base_funding bigint, position_bonus bigint, promotion_reward bigint)
LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 tiers text[] := ARRAY['worldteam','proteam','continental','amateur'];
 bases bigint[] := ARRAY[1500000,1000000,700000,400000];
 promotions bigint[] := ARRAY[300000,150000,100000,0];
 s integer := array_position(tiers,p_source_tier);
 t integer := array_position(tiers,p_target_tier);
 bonuses bigint[];
BEGIN
 IF p_target_season IS NULL OR p_target_season < 1 THEN RAISE EXCEPTION 'Invalid target season'; END IF;
 IF p_target_season = 1 THEN RETURN QUERY SELECT 0::bigint,0::bigint,0::bigint; RETURN; END IF;
 IF s IS NULL OR t IS NULL THEN RAISE EXCEPTION 'Unknown tier'; END IF;
 IF abs(s-t)>1 THEN RAISE EXCEPTION 'Non-adjacent movement requires review'; END IF;
 IF s=t AND (p_final_position IS NULL OR p_final_position<1) THEN RAISE EXCEPTION 'Missing final position'; END IF;
 bonuses := CASE t WHEN 1 THEN ARRAY[500000,475000,450000,425000,400000,375000,350000,325000,300000,275000,250000,225000,200000,175000,150000,125000,100000,75000,50000,20000]::bigint[] WHEN 2 THEN ARRAY[300000,285000,270000,255000,240000,225000,210000,195000,180000,165000,150000,135000,120000,105000,90000,75000,60000,45000,30000,20000]::bigint[] WHEN 3 THEN ARRAY[200000,190000,180000,170000,160000,150000,140000,130000,120000,110000,100000,90000,80000,70000,60000,50000,40000,30000,20000,10000]::bigint[] WHEN 4 THEN ARRAY[100000,95000,90000,85000,80000,75000,70000,65000,60000,55000,50000,45000,40000,35000,30000,25000,20000,15000,12500,10000]::bigint[] END;
 RETURN QUERY SELECT bases[t], CASE WHEN s=t THEN bonuses[least(p_final_position,20)] ELSE 0::bigint END, CASE WHEN t<s THEN promotions[t] ELSE 0::bigint END;
END;
$$;
REVOKE ALL ON FUNCTION public.calculate_team_annual_funding_v1(integer,text,text,integer) FROM PUBLIC, anon, authenticated;


-- ===== policy-test.sql =====
-- Exact annual funding regression: 80 position values, 6 movement cases, Season 1 no-op.
DO $$
DECLARE r record; movement record; t text; i integer; expected_bonus bigint; expected_base bigint;
 bonuses bigint[];
BEGIN
FOR t IN SELECT unnest(ARRAY['worldteam','proteam','continental','amateur']) LOOP
 bonuses := CASE t
 WHEN 'worldteam' THEN ARRAY[500000,475000,450000,425000,400000,375000,350000,325000,300000,275000,250000,225000,200000,175000,150000,125000,100000,75000,50000,20000]::bigint[]
 WHEN 'proteam' THEN ARRAY[300000,285000,270000,255000,240000,225000,210000,195000,180000,165000,150000,135000,120000,105000,90000,75000,60000,45000,30000,20000]::bigint[]
 WHEN 'continental' THEN ARRAY[200000,190000,180000,170000,160000,150000,140000,130000,120000,110000,100000,90000,80000,70000,60000,50000,40000,30000,20000,10000]::bigint[]
 ELSE ARRAY[100000,95000,90000,85000,80000,75000,70000,65000,60000,55000,50000,45000,40000,35000,30000,25000,20000,15000,12500,10000]::bigint[] END;
 expected_base := CASE t WHEN 'worldteam' THEN 1500000 WHEN 'proteam' THEN 1000000 WHEN 'continental' THEN 700000 ELSE 400000 END;
 FOR i IN 1..25 LOOP
   SELECT * INTO STRICT r FROM public.calculate_team_annual_funding_v1(2,t,t,i);
   expected_bonus:=bonuses[least(i,20)];
   IF r.base_funding<>expected_base OR r.position_bonus<>expected_bonus OR r.promotion_reward<>0 THEN
     RAISE EXCEPTION 'Same-tier mismatch: tier %, position %, got %, %, % expected %, %, 0',t,i,r.base_funding,r.position_bonus,r.promotion_reward,expected_base,expected_bonus;
   END IF;
 END LOOP;
END LOOP;
FOR r IN SELECT * FROM (VALUES
 ('proteam','worldteam',1800000::bigint),
 ('continental','proteam',1150000::bigint),
 ('amateur','continental',800000::bigint),
 ('worldteam','proteam',1000000::bigint),
 ('proteam','continental',700000::bigint),
 ('continental','amateur',400000::bigint)
) x(source_tier,target_tier,expected_total)
LOOP
 SELECT * INTO STRICT movement FROM public.calculate_team_annual_funding_v1(2,r.source_tier,r.target_tier,1);
 IF movement.base_funding+movement.position_bonus+movement.promotion_reward<>r.expected_total THEN
   RAISE EXCEPTION 'Movement mismatch: % -> % got %, expected %',r.source_tier,r.target_tier,movement.base_funding+movement.position_bonus+movement.promotion_reward,r.expected_total;
 END IF;
END LOOP;
SELECT * INTO STRICT r FROM public.calculate_team_annual_funding_v1(1,'worldteam','worldteam',1);
IF r.base_funding+r.position_bonus+r.promotion_reward<>0 THEN RAISE EXCEPTION 'Season 1 must remain unchanged'; END IF;
RAISE NOTICE 'PASS: 100 exact ranking checks, 6 movement checks, Season 1 no-op';
END $$;


-- ===== annual-growth-regression.sql =====
-- Sponsor annual growth formula: compound 5% from Season 2, no Season 1 change.
DO $$
DECLARE s integer; factor numeric; actual bigint; expected bigint;
BEGIN
 FOR s IN 1..10 LOOP
   factor:=power(1.05::numeric,s-1);
   actual:=round(1000000::numeric*factor)::bigint;
   expected:=CASE s
     WHEN 1 THEN 1000000 WHEN 2 THEN 1050000 WHEN 3 THEN 1102500
     WHEN 4 THEN 1157625 WHEN 5 THEN 1215506 WHEN 6 THEN 1276282
     WHEN 7 THEN 1340096 WHEN 8 THEN 1407100 WHEN 9 THEN 1477455
     WHEN 10 THEN 1551328 END;
   IF actual<>expected THEN RAISE EXCEPTION 'Sponsor growth mismatch in season %: got %, expected %',s,actual,expected; END IF;
 END LOOP;
 RAISE NOTICE 'PASS: 10 seasons of compound 5%% sponsor growth';
END $$;


-- ===== ledger-v2.sql =====
-- Review only. Uses the verified finance ledger schema. Not a production migration.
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



-- ===== reward-preview-v2.sql =====
CREATE OR REPLACE FUNCTION public.run_competition_rewards_v2(p_source_season integer, p_dry_run boolean DEFAULT true)
 RETURNS TABLE(reward_grant_id uuid, club_id uuid, club_name text, division text, snapshot_tier text, final_position integer, cash_total bigint, coin_total integer, reward_details jsonb, finance_transaction_id uuid, owner_user_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_timeline uuid;
begin
  if auth.role()<>'service_role' then
    raise exception 'Only service_role can run competition rewards';
  end if;
  if p_source_season is null or p_source_season<=0 then
    raise exception 'p_source_season must be a positive integer';
  end if;
  if not exists(select 1 from public.team_ranking_season_snapshots s where s.season_number=p_source_season) then
    raise exception 'No team ranking snapshot exists for season %',p_source_season;
  end if;
  select timeline_id into v_timeline from public.season_transition_control_v1 where id=true;

  return query
  with snap as (
    select s.season_number,s.division,s.club_id,s.club_name,s.country_code,s.club_tier,
           s.final_position,s.points,s.is_ai,s.is_active,c.owner_user_id,c.deleted_at
    from public.team_ranking_season_snapshots s
    join public.clubs c on c.id=s.club_id
    where s.season_number=p_source_season and c.deleted_at is null
  ), sporting as (
    select distinct on (m.club_id)
      m.club_id,m.movement_type,m.source_tier,m.source_division,m.source_position,
      m.target_tier,m.target_division,m.playoff_pool,m.playoff_pool_rank,m.playoff_winner,
      m.transition_run_id
    from public.competition_transition_movements_v1 m
    join public.season_transition_runs_v1 tr on tr.id=m.transition_run_id
    where m.source_season=p_source_season
      and m.target_season=p_source_season+1
      and m.phase='sporting'
      and tr.timeline_id=v_timeline
      and tr.status in ('running','completed')
    order by m.club_id,tr.started_at desc,m.id desc
  ), calc as (
    select s.*,sp.movement_type,sp.target_tier,sp.target_division,sp.playoff_pool,sp.playoff_pool_rank,sp.playoff_winner,
      case
        when s.division='WORLD' and s.final_position=1 then 1000000
        when s.division='WORLD' and s.final_position in (2,3) then 500000
        when s.division='WORLD' and s.final_position in (4,5) then 250000
        when s.division='WORLD' and s.final_position between 6 and 10 then 100000
        when s.club_tier='proteam' and s.final_position=1 then 400000
        when s.club_tier='proteam' and s.final_position in (2,3,4) then 150000
        when s.club_tier='continental' and s.final_position=1 then 300000
        when s.club_tier='continental' and s.final_position in (2,3,4) then 100000
        when s.club_tier='amateur' and s.division in ('WESTERN_EUROPE','CENTRAL_EUROPE','SOUTHERN_BALKAN_EUROPE','NORTHERN_EASTERN_EUROPE') and s.final_position=1 then 200000
        when s.club_tier='amateur' and s.division in ('WESTERN_EUROPE','CENTRAL_EUROPE','SOUTHERN_BALKAN_EUROPE','NORTHERN_EASTERN_EUROPE') and s.final_position in (2,3) then 75000
        when s.club_tier='amateur' and s.division in ('NORTH_AMERICA','SOUTH_AMERICA','WEST_NORTH_AFRICA','CENTRAL_SOUTH_AFRICA','WEST_CENTRAL_ASIA','SOUTH_ASIA','EAST_SOUTHEAST_ASIA') and s.final_position=1 then 200000
        when s.club_tier='amateur' and s.division in ('NORTH_AMERICA','SOUTH_AMERICA','WEST_NORTH_AFRICA','CENTRAL_SOUTH_AFRICA','WEST_CENTRAL_ASIA','SOUTH_ASIA','EAST_SOUTHEAST_ASIA') and s.final_position in (2,3,4) then 75000
        when s.club_tier='amateur' and s.division='OCEANIA' and s.final_position=1 then 200000
        when s.club_tier='amateur' and s.division='OCEANIA' and s.final_position in (2,3) then 100000
        else 0 end::bigint as base_cash,
      case
        when s.division='WORLD' and s.final_position=1 then 100
        when s.division='WORLD' and s.final_position in (2,3) then 50
        when s.division='WORLD' and s.final_position in (4,5) then 30
        when s.division='WORLD' and s.final_position between 6 and 10 then 20
        when s.club_tier='proteam' and s.final_position=1 then 30
        when s.club_tier='continental' and s.final_position=1 then 20
        else 0 end::integer as base_coins,
      0::bigint as promo_cash,
      case
        when s.division='WORLD' and s.final_position between 1 and 10 then 'WORLD_'||s.final_position::text
        when s.club_tier='proteam' and s.final_position=1 then 'PRO_WINNER'
        when s.club_tier='proteam' and s.final_position in (2,3,4) then 'PRO_PLAYOFF_PLACE'
        when s.club_tier='continental' and s.final_position=1 then 'CONTINENTAL_WINNER'
        when s.club_tier='continental' and s.final_position in (2,3,4) then 'CONTINENTAL_PLAYOFF_PLACE'
        when s.club_tier='amateur' and s.division in ('WESTERN_EUROPE','CENTRAL_EUROPE','SOUTHERN_BALKAN_EUROPE','NORTHERN_EASTERN_EUROPE','NORTH_AMERICA','SOUTH_AMERICA','WEST_NORTH_AFRICA','CENTRAL_SOUTH_AFRICA','WEST_CENTRAL_ASIA','SOUTH_ASIA','EAST_SOUTHEAST_ASIA') and s.final_position=1 then 'AMATEUR_DIRECT_PROMOTION'
        when s.club_tier='amateur' and s.division in ('WESTERN_EUROPE','CENTRAL_EUROPE','SOUTHERN_BALKAN_EUROPE','NORTHERN_EASTERN_EUROPE','NORTH_AMERICA','SOUTH_AMERICA','WEST_NORTH_AFRICA','CENTRAL_SOUTH_AFRICA','WEST_CENTRAL_ASIA','SOUTH_ASIA','EAST_SOUTHEAST_ASIA') and s.final_position in (2,3,4) then 'AMATEUR_PLAYOFF_PLACE'
        when s.club_tier='amateur' and s.division='OCEANIA' and s.final_position=1 then 'AMATEUR_DIRECT_PROMOTION'
        when s.club_tier='amateur' and s.division='OCEANIA' and s.final_position=2 then 'AMATEUR_OCEANIA_DIRECT_2'
        when s.club_tier='amateur' and s.division='OCEANIA' and s.final_position=3 then 'AMATEUR_OCEANIA_DIRECT_3'
        else null end::text as base_code,
      null::text as promo_code
    from snap s left join sporting sp on sp.club_id=s.club_id
  ), rewards as (
    select c.club_id,c.club_name,c.division,c.club_tier as snapshot_tier,c.final_position,c.owner_user_id,
           (c.base_cash+c.promo_cash)::bigint as cash_total,c.base_coins::integer as coin_total,
           case
             when c.base_code is null and c.promo_code is null then '[]'::jsonb
             when c.promo_cash>0 and c.promo_code is not null then jsonb_build_array(
               jsonb_build_object('code',c.base_code,'cash',c.base_cash,'coins',c.base_coins),
               jsonb_build_object('code',c.promo_code,'cash',c.promo_cash,'coins',0,'movement_type',c.movement_type,'playoff_pool',c.playoff_pool,'playoff_pool_rank',c.playoff_pool_rank)
             )
             else jsonb_build_array(jsonb_build_object('code',c.base_code,'cash',c.base_cash,'coins',c.base_coins))
           end as reward_details
    from calc c
    where (c.base_cash+c.promo_cash)>0 or c.base_coins>0
  )
  select null::uuid,r.club_id,r.club_name,r.division,r.snapshot_tier,r.final_position,
         r.cash_total,r.coin_total,r.reward_details,null::uuid,r.owner_user_id
  from rewards r
  order by r.division,r.final_position,r.club_name;

  if not p_dry_run then
    raise exception 'Live mode disabled in this preview version. Use p_dry_run = true.';
  end if;
end;
$function$;

-- ===== reward-transition-check-v2.sql =====
CREATE OR REPLACE FUNCTION public.run_finances_rewards_season_transition_v1(p_transition_run_id uuid, p_source_season integer, p_target_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_preview_count integer;
  v_cash bigint;
  v_user_coins integer;
  v_bad_promo integer;
  v_structural_promo integer;
  v_expected_playoff integer;
  v_all_sporting_playoff integer;
  v_removed_playoff integer;
  v_actual_playoff integer;
begin
  if p_target_season<>p_source_season+1 then raise exception 'run_finances_rewards_season_transition_v1: target must equal source+1'; end if;
  if not exists(select 1 from public.season_transition_runs_v1 where id=p_transition_run_id and source_season=p_source_season and target_season=p_target_season and status='running') then
    raise exception 'run_finances_rewards_season_transition_v1: transition run is not running/matching';
  end if;
  if exists(select 1 from public.season_reward_guard where source_season=p_source_season)
     or exists(select 1 from public.club_season_reward_grants where source_season=p_source_season) then
    raise exception 'run_finances_rewards_season_transition_v1: source season rewards were already applied before transition completion';
  end if;

  select count(*),coalesce(sum(cash_total),0),coalesce(sum(coin_total) filter(where owner_user_id is not null),0)
  into v_preview_count,v_cash,v_user_coins
  from public.run_competition_rewards_v2(p_source_season,true);

  select count(*) into v_actual_playoff
  from public.run_competition_rewards_v2(p_source_season,true) r
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'));

  select count(*) into v_all_sporting_playoff
  from public.competition_transition_movements_v1 m
  where m.transition_run_id=p_transition_run_id and m.phase='sporting' and m.movement_type='playoff_promotion';

  -- A club removed for season-end inactivity is not a payable reward recipient even if its
  -- sporting result qualified for promotion. The sporting movement remains in history.
  select count(*) into v_expected_playoff
  from public.competition_transition_movements_v1 m
  join public.clubs c on c.id=m.club_id
  where m.transition_run_id=p_transition_run_id and m.phase='sporting' and m.movement_type='playoff_promotion'
    and c.deleted_at is null;

  v_removed_playoff:=v_all_sporting_playoff-v_expected_playoff;

  select count(*) into v_bad_promo
  from public.run_competition_rewards_v2(p_source_season,true) r
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'))
    and not exists(select 1 from public.competition_transition_movements_v1 m where m.transition_run_id=p_transition_run_id and m.club_id=r.club_id and m.phase='sporting' and m.movement_type='playoff_promotion');

  select count(*) into v_structural_promo
  from public.run_competition_rewards_v2(p_source_season,true) r
  join public.competition_transition_movements_v1 m on m.transition_run_id=p_transition_run_id and m.club_id=r.club_id and m.phase in ('structural_fill','structural_trim')
  where exists(select 1 from jsonb_array_elements(r.reward_details) d where d->>'code' in ('PRO_PLAYOFF_PROMOTION','CONTINENTAL_PLAYOFF_PROMOTION','AMATEUR_PLAYOFF_PROMOTION'));

  if v_preview_count=0 or v_bad_promo<>0 or v_structural_promo<>0 or v_actual_playoff<>0 then
    raise exception 'run_finances_rewards_season_transition_v1: reward preview failed integrity checks (preview %, actual_playoff %, payable_expected %, all_sporting %, removed %, bad %, structural %)',
      v_preview_count,v_actual_playoff,v_expected_playoff,v_all_sporting_playoff,v_removed_playoff,v_bad_promo,v_structural_promo;
  end if;

  return jsonb_build_object('ok',true,'source_season',p_source_season,'target_season',p_target_season,
    'reward_status','pending_post_transition_apply','preview_reward_rows',v_preview_count,'preview_gross_cash',v_cash,
    'preview_user_coin_total',v_user_coins,'sporting_playoff_promotions_all',v_all_sporting_playoff,
    'sporting_playoff_promotions_payable',v_expected_playoff,'sporting_playoff_promotions_removed_inactive',v_removed_playoff);
end;
$function$;


-- ===== sponsor-main-growth-v2.sql =====
CREATE OR REPLACE FUNCTION public.sponsor_finalize_main_offer_portfolio_v5(p_club_id uuid, p_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_base jsonb;
  v_club public.clubs%rowtype;
  v_desired_naming integer := 0;
  v_fixed_naming integer := 0;
  v_missing_naming integer := 0;
  v_auto_naming integer := 0;
  v_standard_reference_total bigint := 0;
  v_offer record;
  v_base_total bigint;
  v_full_total bigint;
  v_full_guaranteed bigint;
  v_full_bonus bigint;
  v_current_total bigint;
  v_current_guaranteed bigint;
  v_current_bonus bigint;
  v_monthly bigint;
  v_factor numeric;
  v_guarantee_share numeric;
  v_bonus_share numeric;
  v_uplift numeric;
  v_rotation_stamp text;
  v_stored_rotation_stamp text;
  v_preview jsonb;
  v_preview_total bigint;
  v_previewed integer := 0;
begin
  v_base := public.sponsor_finalize_main_offer_portfolio_v3(p_club_id, p_season);

  select * into v_club
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
    and c.is_active = true
    and coalesce(c.club_type::text, 'main') = 'main'
  limit 1;

  if not found then raise exception 'Live main club not found.'; end if;

  case v_club.club_tier
    when 'worldteam' then v_desired_naming := 2;
    when 'proteam' then v_desired_naming := 1;
    else v_desired_naming := 0;
  end case;

  update public.club_sponsor_offers o
  set main_sponsor_deal_type='standard',
      naming_rights_uplift_pct=0,
      metadata=(coalesce(o.metadata,'{}'::jsonb)-array[
        'season_display_name','naming_rights_display_name','full_display_name',
        'full_display_name_preview','team_name_preview','branding_locked_fields'
      ]) || jsonb_build_object(
        'auto_generated_naming_rights',false,
        'naming_rights_policy_version','v5_standard_reference_30_50'
      )
  where o.club_id=p_club_id
    and o.season_number=p_season
    and o.sponsor_kind='main'
    and o.status='offered'
    and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    and coalesce((o.metadata->>'auto_generated_naming_rights')::boolean,false)=true;

  select count(*)::integer into v_fixed_naming
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='naming_rights';

  v_missing_naming:=greatest(0,v_desired_naming-v_fixed_naming);

  for v_offer in
    select o.id, sc.name as company_name,
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end as base_total
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
      and coalesce(o.main_sponsor_deal_type,'standard')<>'naming_rights'
      and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    order by
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end desc,
      md5(o.id::text||'|naming-slot-v5|'||p_season::text)
    limit v_missing_naming
  loop
    v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
    update public.club_sponsor_offers o
    set main_sponsor_deal_type='naming_rights',
        naming_rights_uplift_pct=v_uplift,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
          'requires_team_name_change',true,'naming_rights_uplift_pct',v_uplift,
          'season_display_name',v_offer.company_name||' Team',
          'naming_rights_display_name',v_offer.company_name||' Team',
          'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
          'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
          'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
          'auto_generated_naming_rights',true,
          'naming_rights_policy_version','v5_standard_reference_30_50',
          'naming_rights_minimum_premium_pct',30,
          'naming_rights_maximum_premium_pct',50)
    where o.id=v_offer.id;
    v_auto_naming:=v_auto_naming+1;
  end loop;

  select coalesce(max(case
    when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
      then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
    else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end),0)::bigint
  into v_standard_reference_total
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='standard';

  if v_standard_reference_total<=0 then
    select coalesce(max(greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))),0)::bigint
    into v_standard_reference_total
    from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered';
  end if;

  for v_offer in
    select o.*, sc.name as company_name
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
    order by o.created_at,o.id
  loop
    v_rotation_stamp:=coalesce(v_offer.metadata->>'last_rotated_game_month','')||':'||coalesce(v_offer.metadata->>'last_rotated_game_day','');
    if v_rotation_stamp=':' then v_rotation_stamp:='none'; end if;
    v_stored_rotation_stamp:=coalesce(v_offer.metadata->>'economic_model_v5_rotation_stamp','none');

    if v_rotation_stamp<>'none'
       and v_rotation_stamp is distinct from v_stored_rotation_stamp then
      -- A genuinely rotated offer has a new raw guarantee + bonus base.
      v_base_total:=greatest(0,
        coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)
        +coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0));
    elsif coalesce(v_offer.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$' then
      -- Reuse the persisted raw base for an unchanged offer; never grow an
      -- already-grown full-season amount again on repeated finalization.
      v_base_total:=(v_offer.metadata->>'economic_model_v5_base_contract_total')::bigint;
    else
      v_base_total:=greatest(0,
        coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)
        +coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0));
    end if;

    if coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then
      v_uplift:=coalesce(v_offer.naming_rights_uplift_pct,0);
      if v_uplift<30 or v_uplift>50 then
        v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
      end if;
      v_full_total:=round(v_standard_reference_total::numeric*(1+v_uplift/100.0))::bigint;
      v_guarantee_share:=78+(((('x'||substr(md5(v_offer.id::text||'|naming-guarantee-share-v5'),1,8))::bit(32)::bigint)%601)::numeric/100.0);
    else
      v_uplift:=0;
      v_full_total:=v_base_total;
      v_guarantee_share:=65+(((('x'||substr(md5(v_offer.id::text||'|standard-guarantee-share-v5'),1,8))::bit(32)::bigint)%1001)::numeric/100.0);
    end if;
    -- Compound annual sponsor growth, applied once to the raw season offer total.
    -- v_base_total remains unscaled so refreshes never compound repeatedly.
    v_full_total:=round(v_full_total::numeric*power(1.05::numeric,greatest(0,p_season-1)))::bigint;

    v_guarantee_share:=greatest(0,least(100,v_guarantee_share));
    v_bonus_share:=100-v_guarantee_share;
    v_full_guaranteed:=floor(v_full_total::numeric*v_guarantee_share/100.0)::bigint;
    v_full_bonus:=greatest(0,v_full_total-v_full_guaranteed);

    v_factor:=greatest(0.01,least(1.0,coalesce(v_offer.proration_factor,
      case when coalesce(v_offer.coverage_months,0)>0 then v_offer.coverage_months::numeric/12.0 else 1.0 end)));
    v_current_total:=round(v_full_total::numeric*v_factor)::bigint;
    v_current_guaranteed:=floor(v_full_guaranteed::numeric*v_factor)::bigint;
    v_current_bonus:=greatest(0,v_current_total-v_current_guaranteed);
    v_monthly:=case when coalesce(v_offer.coverage_months,0)>0
      then floor(v_current_guaranteed::numeric/v_offer.coverage_months)::bigint else v_current_guaranteed end;

    update public.club_sponsor_offers o
    set naming_rights_uplift_pct=v_uplift,
        full_season_guaranteed_amount=v_full_guaranteed,
        full_season_bonus_pool_amount=v_full_bonus,
        guaranteed_amount=v_current_guaranteed,
        bonus_pool_amount=v_current_bonus,
        monthly_amount=v_monthly,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'economic_model_version','v6_annual_growth_5pct',
          'economic_model_v5_base_contract_total',v_base_total,
          'annual_growth_rate_pct',5,
          'annual_growth_factor',power(1.05::numeric,greatest(0,p_season-1)),
          'economic_model_v5_rotation_stamp',v_rotation_stamp,
          'full_season_contract_total_value',v_full_total,
          'contract_total_value',v_current_total,
          'guaranteed_share_pct',round(v_guarantee_share,2),
          'bonus_share_pct',round(v_bonus_share,2),
          'guaranteed_amount',v_current_guaranteed,
          'bonus_pool_amount',v_current_bonus,
          'naming_rights_reference_standard_total',v_standard_reference_total,
          'naming_rights_uplift_pct',v_uplift,
          'bonus_balance_policy','scaled_objectives_approx_90k_each',
          'economics_refreshed_at',now())||case
            when coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then jsonb_build_object(
              'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
              'requires_team_name_change',true,
              'season_display_name',v_offer.company_name||' Team',
              'naming_rights_display_name',v_offer.company_name||' Team',
              'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
              'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
              'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
              'naming_rights_policy_version','v5_standard_reference_30_50',
              'naming_rights_minimum_premium_pct',30,
              'naming_rights_maximum_premium_pct',50)
            else jsonb_build_object('deal_type','standard','main_sponsor_deal_type','standard','requires_team_name_change',false) end
    where o.id=v_offer.id;
  end loop;

  for v_offer in
    select o.id from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
  loop
    v_preview:=public.sponsor_build_offer_preview_objectives_v3(v_offer.id);
    select coalesce(sum((x.value->>'estimated_reward_amount')::bigint),0)::bigint
    into v_preview_total from jsonb_array_elements(coalesce(v_preview,'[]'::jsonb)) as x(value);
    update public.club_sponsor_offers o
    set metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
      'preview_objectives',coalesce(v_preview,'[]'::jsonb),
      'preview_objectives_version','v3_scaled_exact_races',
      'preview_objective_count',jsonb_array_length(coalesce(v_preview,'[]'::jsonb)),
      'preview_objective_total_reward',v_preview_total,
      'preview_objectives_match_bonus_pool',v_preview_total=coalesce(o.bonus_pool_amount,0),
      'preview_objectives_refreshed_at',now())
    where o.id=v_offer.id;
    v_previewed:=v_previewed+1;
  end loop;

  return coalesce(v_base,'{}'::jsonb)||jsonb_build_object(
    'economic_model_version','v6_annual_growth_5pct',
    'naming_policy_version','v5_standard_reference_30_50',
    'standard_reference_total',v_standard_reference_total,
    'desired_naming_rights',v_desired_naming,
    'fixed_naming_rights',v_fixed_naming,
    'auto_naming_rights_prepared',v_auto_naming,
    'standard_guarantee_share_range',jsonb_build_array(65,75),
    'naming_guarantee_share_range',jsonb_build_array(78,84),
    'preview_policy_version','v3_scaled_exact_races',
    'offers_previewed',v_previewed);
end;
$function$;
-- ===== sponsor-technical-growth-v2.sql =====
CREATE OR REPLACE FUNCTION public.sponsor_technical_offer_annual_growth_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_tier text;
  v_min bigint;
  v_max bigint;
  v_growth_factor numeric;
  v_factor numeric;
  v_coverage integer;
  v_raw_base bigint;
begin
  if new.sponsor_kind <> 'technical' or new.status <> 'offered' then
    return new;
  end if;

  select c.club_tier::text into v_tier
  from public.clubs c where c.id=new.club_id;
  if v_tier is null then return new; end if;

  case v_tier
    when 'continental' then v_min:=12000; v_max:=30000;
    when 'proteam' then v_min:=30000; v_max:=75000;
    when 'worldteam' then v_min:=75000; v_max:=180000;
    else return new;
  end case;

  v_growth_factor:=power(1.05::numeric,greatest(0,new.season_number-1));
  if tg_op='INSERT' then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount
     or new.last_refreshed_game_month is distinct from old.last_refreshed_game_month
     or new.last_refreshed_game_day is distinct from old.last_refreshed_game_day then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(new.metadata->>'technical_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(new.metadata->>'technical_annual_growth_base_amount')::bigint;
  else
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  end if;

  if v_raw_base<v_min or v_raw_base>v_max then
    case v_tier
      when 'continental' then v_raw_base:=floor(random()*(30000-12000+1)+12000)::bigint;
      when 'proteam' then v_raw_base:=floor(random()*(75000-30000+1)+30000)::bigint;
      when 'worldteam' then v_raw_base:=floor(random()*(180000-75000+1)+75000)::bigint;
    end case;
  end if;
  v_min:=round(v_min::numeric*v_growth_factor)::bigint;
  v_max:=round(v_max::numeric*v_growth_factor)::bigint;

  new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  v_factor:=greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage:=greatest(1,coalesce(new.coverage_months,12));
  new.full_season_bonus_pool_amount:=0;
  new.guaranteed_amount:=round(new.full_season_guaranteed_amount::numeric*v_factor)::bigint;
  new.bonus_pool_amount:=0;
  new.monthly_amount:=round(new.guaranteed_amount::numeric/v_coverage)::bigint;
  new.metadata:=coalesce(new.metadata,'{}'::jsonb)||jsonb_build_object(
    'technical_economic_model_version','v2_annual_growth_5pct_raw_base',
    'technical_annual_growth_base_amount',v_raw_base,
    'technical_full_season_min',v_min,
    'technical_full_season_max',v_max,
    'annual_growth_rate_pct',5,
    'annual_growth_factor',v_growth_factor,
    'technical_growth_guard_applied_at',now()
  );
  return new;
end;
$function$;

DROP TRIGGER IF EXISTS trg_sponsor_technical_annual_growth_guard_v1 ON public.club_sponsor_offers;
CREATE TRIGGER trg_sponsor_technical_annual_growth_guard_v1
BEFORE INSERT OR UPDATE OF sponsor_kind,status,full_season_guaranteed_amount,
  proration_factor,coverage_months,guaranteed_amount,monthly_amount,
  bonus_pool_amount,full_season_bonus_pool_amount,last_refreshed_game_month,
  last_refreshed_game_day
ON public.club_sponsor_offers
FOR EACH ROW EXECUTE FUNCTION public.sponsor_technical_offer_annual_growth_guard_v1();

CREATE OR REPLACE FUNCTION public.sponsor_generate_offers_core_v1(p_club_id uuid, p_force boolean DEFAULT false)
 RETURNS TABLE(season_number integer, game_month integer, coverage_months integer, proration_factor numeric, inserted_count integer, main_offers integer, secondary_offers integer, technical_offers integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_owner_user_id uuid;
  v_club_tier public.club_tier;
  v_club_country_code text;
  v_club_group_code text;

  v_season integer;
  v_game_month integer;
  v_coverage_months integer;
  v_proration_factor numeric(8,4);

  v_target_main integer := 0;
  v_target_secondary integer := 0;
  v_target_technical integer := 0;

  v_inserted_count integer := 0;
  v_main_offers integer := 0;
  v_secondary_offers integer := 0;
  v_technical_offers integer := 0;

  v_signed_secondary_count integer := 0;

  v_full_guaranteed bigint := 0;
  v_full_bonus bigint := 0;
  v_guaranteed bigint := 0;
  v_bonus bigint := 0;
  v_monthly bigint := 0;
  v_discount numeric(5,2) := null;
  v_preview_count integer := 0;

  v_offer_expires_at date;
  v_notification_title text;
  v_notification_message text;

  r record;
begin
  if p_club_id is null then
    raise exception 'p_club_id is required';
  end if;

  if auth.role() <> 'service_role' and auth.uid() is null then
    raise exception 'You must be authenticated';
  end if;

  select
    c.owner_user_id,
    c.club_tier,
    upper(c.country_code)
  into
    v_owner_user_id,
    v_club_tier,
    v_club_country_code
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
  limit 1;

  if v_owner_user_id is null then
    raise exception 'Club not found or deleted';
  end if;

  if auth.role() <> 'service_role' and v_owner_user_id <> auth.uid() then
    raise exception 'You do not own this club';
  end if;

  select cgm.group_code
  into v_club_group_code
  from public.country_market_group_members cgm
  where upper(cgm.country_code) = v_club_country_code
  limit 1;

  v_season := public.get_current_season_number();
  v_game_month := public.get_current_game_month();
  v_coverage_months := greatest(1, 13 - v_game_month);
  v_proration_factor := round((v_coverage_months::numeric / 12.0), 4);
  v_offer_expires_at := public.get_game_date_for_season_end(v_season);

  if not p_force and exists (
    select 1
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
  ) then
    return query
    select
      v_season,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      0 as inserted_count,
      count(*) filter (where o.sponsor_kind = 'main' and o.status = 'offered')::integer as main_offers,
      count(*) filter (where o.sponsor_kind = 'secondary' and o.status = 'offered')::integer as secondary_offers,
      count(*) filter (where o.sponsor_kind = 'technical' and o.status = 'offered')::integer as technical_offers
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season;
    return;
  end if;

  if p_force then
    delete from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status <> 'accepted';
  end if;

  case v_club_tier
    when 'worldteam' then
      v_target_main := 15;
      v_target_secondary := 7;
      v_target_technical := 6;
    when 'proteam' then
      v_target_main := 10;
      v_target_secondary := 7;
      v_target_technical := 4;
    when 'continental' then
      v_target_main := 6;
      v_target_secondary := 7;
      v_target_technical := 2;
    when 'amateur' then
      v_target_main := 3;
      v_target_secondary := 7;
      v_target_technical := 1;
    else
      v_target_main := 0;
      v_target_secondary := 0;
      v_target_technical := 0;
  end case;

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'main'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_main := 0;
  end if;

  select count(*)
  into v_signed_secondary_count
  from public.club_sponsors s
  where s.club_id = p_club_id
    and s.season_number = v_season
    and s.sponsor_kind = 'secondary'
    and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive');

  v_target_secondary := greatest(0, v_target_secondary - v_signed_secondary_count);

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'technical'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_technical := 0;
  end if;

  -- MAIN
  for r in
    with candidates as (
      select
        sc.id,
        sc.name,
        sc.country_code,
        sc.logo_url,
        sponsor_cgm.group_code as sponsor_group_code,
        case
          when upper(sc.country_code) = v_club_country_code then 0
          when v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code then 1
          when v_club_tier = 'worldteam' then 2
          else 9
        end as priority_bucket
      from public.sponsor_companies sc
      left join public.country_market_group_members sponsor_cgm
        on upper(sponsor_cgm.country_code) = upper(sc.country_code)
      where sc.is_active = true
        and sc.sponsor_kind = 'main'
        and not exists (
          select 1
          from public.club_sponsors s
          where s.club_id = p_club_id
            and s.season_number = v_season
            and s.company_id = sc.id
        )
        and not exists (
          select 1
          from public.club_sponsor_offers o
          where o.club_id = p_club_id
            and o.season_number = v_season
            and o.company_id = sc.id
        )
        and (
          upper(sc.country_code) = v_club_country_code
          or (v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code)
          or v_club_tier = 'worldteam'
        )
    )
    select
      c.id,
      c.name,
      c.country_code,
      c.logo_url,
      c.priority_bucket
    from candidates c
    where c.priority_bucket < 9
    order by c.priority_bucket asc, random()
    limit v_target_main
  loop
    v_discount := null;

    -- UPDATED MAIN RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (105000 - 45000 + 1) + 45000)::bigint;
        v_full_bonus := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_full_bonus := floor(random() * (120000 - 45000 + 1) + 45000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (540000 - 270000 + 1) + 270000)::bigint;
        v_full_bonus := floor(random() * (360000 - 180000 + 1) + 180000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (1800000 - 750000 + 1) + 750000)::bigint;
        v_full_bonus := floor(random() * (1350000 - 450000 + 1) + 450000)::bigint;
      else
        v_full_guaranteed := 0;
        v_full_bonus := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := round(v_full_bonus::numeric * v_proration_factor, 0)::bigint;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    v_preview_count := case
      when v_coverage_months >= 9 then 3
      when v_coverage_months >= 5 then 2
      else 1
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'main',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      v_full_bonus,
      v_guaranteed,
      v_bonus,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'preview_objective_count', v_preview_count,
        'market_priority_bucket', r.priority_bucket,
        'market_match', case r.priority_bucket
          when 0 then 'same_country'
          when 1 then 'same_group'
          when 2 then 'worldwide_worldteam'
          else 'other'
        end,
        'preview_focus', case v_club_tier
          when 'amateur' then jsonb_build_array(
            'Build local visibility in sponsor market'
          )
          when 'continental' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish top 10 in sponsor-connected events'
          )
          when 'proteam' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish on podium in sponsor-connected events',
            'Take a strong result in sponsor-connected tours'
          )
          when 'worldteam' then jsonb_build_array(
            'Multiple starts in sponsor market',
            'Win or podium in sponsor-connected events',
            'Multiple top-5 results in sponsor-market events'
          )
          else jsonb_build_array()
        end
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_main_offers := v_main_offers + 1;
  end loop;

  -- SECONDARY
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'secondary'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_secondary
  loop
    v_discount := null;
    v_full_bonus := 0;

    -- UPDATED SECONDARY RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (60000 - 24000 + 1) + 24000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (135000 - 60000 + 1) + 60000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (360000 - 150000 + 1) + 150000)::bigint;
      else
        v_full_guaranteed := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'secondary',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'shared_global_secondary_pool'
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_secondary_offers := v_secondary_offers + 1;
  end loop;

  -- TECHNICAL
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'technical'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_technical
  loop
    v_full_bonus := 0;

    -- UPDATED TECHNICAL RANGES
    case v_club_tier
      when 'continental' then
        v_full_guaranteed := floor(random() * (30000 - 12000 + 1) + 12000)::bigint;
        v_discount := round((5 + random() * 3)::numeric, 2);
      when 'proteam' then
        v_full_guaranteed := floor(random() * (75000 - 30000 + 1) + 30000)::bigint;
        v_discount := round((8 + random() * 4)::numeric, 2);
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_discount := round((10 + random() * 5)::numeric, 2);
      else
        v_full_guaranteed := 0;
        v_discount := null;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'technical',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      v_discount,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'worldwide_technical_pool',
        'annual_growth_rate_pct', 5,
        'annual_growth_factor', power(1.05::numeric,greatest(0,v_season-1))
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_technical_offers := v_technical_offers + 1;
  end loop;

  if v_inserted_count > 0 and v_owner_user_id is not null then
    v_notification_title := format('Sponsor offers ready for season %s', v_season);
    v_notification_message := 'New sponsor offers are available for your team. Choose your sponsors for the current season.';

    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'SPONSOR_SELECTION_REQUIRED',
      v_notification_title,
      v_notification_message,
      '/dashboard/finance',
      jsonb_build_object(
        'club_id', p_club_id,
        'season_number', v_season,
        'game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'inserted_count', v_inserted_count,
        'main_offers', v_main_offers,
        'secondary_offers', v_secondary_offers,
        'technical_offers', v_technical_offers
      )
    );
  end if;

  return query
  select
    v_season,
    v_game_month,
    v_coverage_months,
    v_proration_factor,
    v_inserted_count,
    v_main_offers,
    v_secondary_offers,
    v_technical_offers;
end;
$function$;
-- ===== sponsor-secondary-growth-v2.sql =====
CREATE OR REPLACE FUNCTION public.sponsor_secondary_offer_balance_guard_v2()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_tier text;
  v_min bigint;
  v_max bigint;
  v_factor numeric;
  v_growth_factor numeric;
  v_coverage integer;
  v_raw_base bigint;
begin
  if new.sponsor_kind <> 'secondary' or new.status <> 'offered' then
    return new;
  end if;

  select c.club_tier::text into v_tier
  from public.clubs c
  where c.id=new.club_id;
  if v_tier is null then return new; end if;

  select b.min_amount,b.max_amount into v_min,v_max
  from public.sponsor_secondary_full_guaranteed_bounds_v2(v_tier) b;
  if coalesce(v_max,0)<=0 then return new; end if;

  v_growth_factor:=power(1.05::numeric,greatest(0,new.season_number-1));

  -- Capture a new raw amount only on insert or a genuine rotation. On ordinary
  -- refresh/finalization updates, reuse the persisted raw base and never grow
  -- an already-grown amount a second time.
  if tg_op='INSERT' then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount
     or new.last_refreshed_game_month is distinct from old.last_refreshed_game_month
     or new.last_refreshed_game_day is distinct from old.last_refreshed_game_day then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(new.metadata->>'secondary_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(new.metadata->>'secondary_annual_growth_base_amount')::bigint;
  else
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  end if;

  new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  v_min:=round(v_min::numeric*v_growth_factor)::bigint;
  v_max:=round(v_max::numeric*v_growth_factor)::bigint;

  -- Guard the raw contract against unexpected out-of-band source values.
  if new.full_season_guaranteed_amount<v_min or new.full_season_guaranteed_amount>v_max then
    v_raw_base:=public.sponsor_roll_secondary_full_guaranteed(v_tier);
    new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  end if;

  v_factor:=greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage:=greatest(1,coalesce(new.coverage_months,12));
  new.full_season_bonus_pool_amount:=0;
  new.guaranteed_amount:=round(new.full_season_guaranteed_amount::numeric*v_factor)::bigint;
  new.bonus_pool_amount:=0;
  new.monthly_amount:=round(new.guaranteed_amount::numeric/v_coverage)::bigint;
  new.metadata:=coalesce(new.metadata,'{}'::jsonb)||jsonb_build_object(
    'secondary_economic_model_version','v4_annual_growth_5pct_raw_base',
    'secondary_annual_growth_base_amount',v_raw_base,
    'secondary_full_season_min',v_min,
    'secondary_full_season_max',v_max,
    'annual_growth_rate_pct',5,
    'annual_growth_factor',v_growth_factor,
    'secondary_balance_guard_applied_at',now()
  );
  return new;
end;
$function$;
-- ===== season-transition-wrapper-v2.sql =====
CREATE OR REPLACE FUNCTION public.season_transition_engine_apply_rewards_trusted_v2(p_source_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_prev_claim_role text;
  v_result jsonb;
begin
  v_prev_claim_role := current_setting('request.jwt.claim.role', true);

  perform set_config('request.jwt.claim.role','service_role',true);

  begin
    v_result := public.admin_apply_competition_rewards_after_transition_v1(
      p_source_season
    );
    v_result := v_result || jsonb_build_object(
      'annual_funding', private.apply_team_annual_funding_v1(p_source_season)
    );
  exception when others then
    perform set_config(
      'request.jwt.claim.role',
      coalesce(v_prev_claim_role,''),
      true
    );
    raise;
  end;

  perform set_config(
    'request.jwt.claim.role',
    coalesce(v_prev_claim_role,''),
    true
  );

  return v_result;
end;
$function$;


-- Review-only compatibility overlay; install after growth functions.
CREATE OR REPLACE FUNCTION public.sponsor_finalize_main_offer_portfolio_v5(p_club_id uuid, p_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_base jsonb;
  v_club public.clubs%rowtype;
  v_desired_naming integer := 0;
  v_fixed_naming integer := 0;
  v_missing_naming integer := 0;
  v_auto_naming integer := 0;
  v_standard_reference_total bigint := 0;
  v_offer record;
  v_base_total bigint;
  v_full_total bigint;
  v_full_guaranteed bigint;
  v_full_bonus bigint;
  v_current_total bigint;
  v_current_guaranteed bigint;
  v_current_bonus bigint;
  v_monthly bigint;
  v_factor numeric;
  v_guarantee_share numeric;
  v_bonus_share numeric;
  v_uplift numeric;
  v_rotation_stamp text;
  v_stored_rotation_stamp text;
  v_preview jsonb;
  v_preview_total bigint;
  v_previewed integer := 0;
begin
  IF p_season=1 THEN
declare
  v_base jsonb;
  v_club public.clubs%rowtype;
  v_desired_naming integer := 0;
  v_fixed_naming integer := 0;
  v_missing_naming integer := 0;
  v_auto_naming integer := 0;
  v_standard_reference_total bigint := 0;
  v_offer record;
  v_base_total bigint;
  v_full_total bigint;
  v_full_guaranteed bigint;
  v_full_bonus bigint;
  v_current_total bigint;
  v_current_guaranteed bigint;
  v_current_bonus bigint;
  v_monthly bigint;
  v_factor numeric;
  v_guarantee_share numeric;
  v_bonus_share numeric;
  v_uplift numeric;
  v_rotation_stamp text;
  v_stored_rotation_stamp text;
  v_preview jsonb;
  v_preview_total bigint;
  v_previewed integer := 0;
begin
  v_base := public.sponsor_finalize_main_offer_portfolio_v3(p_club_id, p_season);

  select * into v_club
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
    and c.is_active = true
    and coalesce(c.club_type::text, 'main') = 'main'
  limit 1;

  if not found then raise exception 'Live main club not found.'; end if;

  case v_club.club_tier
    when 'worldteam' then v_desired_naming := 2;
    when 'proteam' then v_desired_naming := 1;
    else v_desired_naming := 0;
  end case;

  update public.club_sponsor_offers o
  set main_sponsor_deal_type='standard',
      naming_rights_uplift_pct=0,
      metadata=(coalesce(o.metadata,'{}'::jsonb)-array[
        'season_display_name','naming_rights_display_name','full_display_name',
        'full_display_name_preview','team_name_preview','branding_locked_fields'
      ]) || jsonb_build_object(
        'auto_generated_naming_rights',false,
        'naming_rights_policy_version','v5_standard_reference_30_50'
      )
  where o.club_id=p_club_id
    and o.season_number=p_season
    and o.sponsor_kind='main'
    and o.status='offered'
    and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    and coalesce((o.metadata->>'auto_generated_naming_rights')::boolean,false)=true;

  select count(*)::integer into v_fixed_naming
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='naming_rights';

  v_missing_naming:=greatest(0,v_desired_naming-v_fixed_naming);

  for v_offer in
    select o.id, sc.name as company_name,
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)) end as base_total
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
      and coalesce(o.main_sponsor_deal_type,'standard')<>'naming_rights'
      and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    order by
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)) end desc,
      md5(o.id::text||'|naming-slot-v5|'||p_season::text)
    limit v_missing_naming
  loop
    v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
    update public.club_sponsor_offers o
    set main_sponsor_deal_type='naming_rights',
        naming_rights_uplift_pct=v_uplift,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
          'requires_team_name_change',true,'naming_rights_uplift_pct',v_uplift,
          'season_display_name',v_offer.company_name||' Team',
          'naming_rights_display_name',v_offer.company_name||' Team',
          'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
          'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
          'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
          'auto_generated_naming_rights',true,
          'naming_rights_policy_version','v5_standard_reference_30_50',
          'naming_rights_minimum_premium_pct',30,
          'naming_rights_maximum_premium_pct',50)
    where o.id=v_offer.id;
    v_auto_naming:=v_auto_naming+1;
  end loop;

  select coalesce(max(case
    when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
      then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
    else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)) end),0)::bigint
  into v_standard_reference_total
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='standard';

  if v_standard_reference_total<=0 then
    select coalesce(max(greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0))),0)::bigint
    into v_standard_reference_total
    from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered';
  end if;

  for v_offer in
    select o.*, sc.name as company_name
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
    order by o.created_at,o.id
  loop
    v_rotation_stamp:=coalesce(v_offer.metadata->>'last_rotated_game_month','')||':'||coalesce(v_offer.metadata->>'last_rotated_game_day','');
    if v_rotation_stamp=':' then v_rotation_stamp:='none'; end if;
    v_stored_rotation_stamp:=coalesce(v_offer.metadata->>'economic_model_v5_rotation_stamp','none');

    if coalesce(v_offer.metadata->>'economic_model_version','')='v5_one_total_split'
       and v_rotation_stamp<>'none'
       and v_rotation_stamp is distinct from v_stored_rotation_stamp then
      v_base_total:=greatest(0,coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0));
    elsif coalesce(v_offer.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$' then
      v_base_total:=(v_offer.metadata->>'economic_model_v5_base_contract_total')::bigint;
    else
      v_base_total:=greatest(0,coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0));
    end if;

    if coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then
      v_uplift:=coalesce(v_offer.naming_rights_uplift_pct,0);
      if v_uplift<30 or v_uplift>50 then
        v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
      end if;
      v_full_total:=round(v_standard_reference_total::numeric*(1+v_uplift/100.0))::bigint;
      v_guarantee_share:=78+(((('x'||substr(md5(v_offer.id::text||'|naming-guarantee-share-v5'),1,8))::bit(32)::bigint)%601)::numeric/100.0);
    else
      v_uplift:=0;
      v_full_total:=v_base_total;
      v_guarantee_share:=65+(((('x'||substr(md5(v_offer.id::text||'|standard-guarantee-share-v5'),1,8))::bit(32)::bigint)%1001)::numeric/100.0);
    end if;

    v_guarantee_share:=greatest(0,least(100,v_guarantee_share));
    v_bonus_share:=100-v_guarantee_share;
    v_full_guaranteed:=floor(v_full_total::numeric*v_guarantee_share/100.0)::bigint;
    v_full_bonus:=greatest(0,v_full_total-v_full_guaranteed);

    v_factor:=greatest(0.01,least(1.0,coalesce(v_offer.proration_factor,
      case when coalesce(v_offer.coverage_months,0)>0 then v_offer.coverage_months::numeric/12.0 else 1.0 end)));
    v_current_total:=round(v_full_total::numeric*v_factor)::bigint;
    v_current_guaranteed:=floor(v_full_guaranteed::numeric*v_factor)::bigint;
    v_current_bonus:=greatest(0,v_current_total-v_current_guaranteed);
    v_monthly:=case when coalesce(v_offer.coverage_months,0)>0
      then floor(v_current_guaranteed::numeric/v_offer.coverage_months)::bigint else v_current_guaranteed end;

    update public.club_sponsor_offers o
    set naming_rights_uplift_pct=v_uplift,
        full_season_guaranteed_amount=v_full_guaranteed,
        full_season_bonus_pool_amount=v_full_bonus,
        guaranteed_amount=v_current_guaranteed,
        bonus_pool_amount=v_current_bonus,
        monthly_amount=v_monthly,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'economic_model_version','v5_one_total_split',
          'economic_model_v5_base_contract_total',v_base_total,
          'economic_model_v5_rotation_stamp',v_rotation_stamp,
          'full_season_contract_total_value',v_full_total,
          'contract_total_value',v_current_total,
          'guaranteed_share_pct',round(v_guarantee_share,2),
          'bonus_share_pct',round(v_bonus_share,2),
          'guaranteed_amount',v_current_guaranteed,
          'bonus_pool_amount',v_current_bonus,
          'naming_rights_reference_standard_total',v_standard_reference_total,
          'naming_rights_uplift_pct',v_uplift,
          'bonus_balance_policy','scaled_objectives_approx_90k_each',
          'economics_refreshed_at',now())||case
            when coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then jsonb_build_object(
              'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
              'requires_team_name_change',true,
              'season_display_name',v_offer.company_name||' Team',
              'naming_rights_display_name',v_offer.company_name||' Team',
              'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
              'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
              'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
              'naming_rights_policy_version','v5_standard_reference_30_50',
              'naming_rights_minimum_premium_pct',30,
              'naming_rights_maximum_premium_pct',50)
            else jsonb_build_object('deal_type','standard','main_sponsor_deal_type','standard','requires_team_name_change',false) end
    where o.id=v_offer.id;
  end loop;

  for v_offer in
    select o.id from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
  loop
    v_preview:=public.sponsor_build_offer_preview_objectives_v3(v_offer.id);
    select coalesce(sum((x.value->>'estimated_reward_amount')::bigint),0)::bigint
    into v_preview_total from jsonb_array_elements(coalesce(v_preview,'[]'::jsonb)) as x(value);
    update public.club_sponsor_offers o
    set metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
      'preview_objectives',coalesce(v_preview,'[]'::jsonb),
      'preview_objectives_version','v3_scaled_exact_races',
      'preview_objective_count',jsonb_array_length(coalesce(v_preview,'[]'::jsonb)),
      'preview_objective_total_reward',v_preview_total,
      'preview_objectives_match_bonus_pool',v_preview_total=coalesce(o.bonus_pool_amount,0),
      'preview_objectives_refreshed_at',now())
    where o.id=v_offer.id;
    v_previewed:=v_previewed+1;
  end loop;

  return coalesce(v_base,'{}'::jsonb)||jsonb_build_object(
    'economic_model_version','v5_one_total_split',
    'naming_policy_version','v5_standard_reference_30_50',
    'standard_reference_total',v_standard_reference_total,
    'desired_naming_rights',v_desired_naming,
    'fixed_naming_rights',v_fixed_naming,
    'auto_naming_rights_prepared',v_auto_naming,
    'standard_guarantee_share_range',jsonb_build_array(65,75),
    'naming_guarantee_share_range',jsonb_build_array(78,84),
    'preview_policy_version','v3_scaled_exact_races',
    'offers_previewed',v_previewed);
end;
  END IF;
  v_base := public.sponsor_finalize_main_offer_portfolio_v3(p_club_id, p_season);

  select * into v_club
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
    and c.is_active = true
    and coalesce(c.club_type::text, 'main') = 'main'
  limit 1;

  if not found then raise exception 'Live main club not found.'; end if;

  case v_club.club_tier
    when 'worldteam' then v_desired_naming := 2;
    when 'proteam' then v_desired_naming := 1;
    else v_desired_naming := 0;
  end case;

  update public.club_sponsor_offers o
  set main_sponsor_deal_type='standard',
      naming_rights_uplift_pct=0,
      metadata=(coalesce(o.metadata,'{}'::jsonb)-array[
        'season_display_name','naming_rights_display_name','full_display_name',
        'full_display_name_preview','team_name_preview','branding_locked_fields'
      ]) || jsonb_build_object(
        'auto_generated_naming_rights',false,
        'naming_rights_policy_version','v5_standard_reference_30_50'
      )
  where o.club_id=p_club_id
    and o.season_number=p_season
    and o.sponsor_kind='main'
    and o.status='offered'
    and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    and coalesce((o.metadata->>'auto_generated_naming_rights')::boolean,false)=true;

  select count(*)::integer into v_fixed_naming
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='naming_rights';

  v_missing_naming:=greatest(0,v_desired_naming-v_fixed_naming);

  for v_offer in
    select o.id, sc.name as company_name,
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end as base_total
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
      and coalesce(o.main_sponsor_deal_type,'standard')<>'naming_rights'
      and coalesce((o.metadata->>'is_renewal_offer')::boolean,false)=false
    order by
      case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end desc,
      md5(o.id::text||'|naming-slot-v5|'||p_season::text)
    limit v_missing_naming
  loop
    v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
    update public.club_sponsor_offers o
    set main_sponsor_deal_type='naming_rights',
        naming_rights_uplift_pct=v_uplift,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
          'requires_team_name_change',true,'naming_rights_uplift_pct',v_uplift,
          'season_display_name',v_offer.company_name||' Team',
          'naming_rights_display_name',v_offer.company_name||' Team',
          'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
          'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
          'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
          'auto_generated_naming_rights',true,
          'naming_rights_policy_version','v5_standard_reference_30_50',
          'naming_rights_minimum_premium_pct',30,
          'naming_rights_maximum_premium_pct',50)
    where o.id=v_offer.id;
    v_auto_naming:=v_auto_naming+1;
  end loop;

  select coalesce(max(case
    when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
      then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
    else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end),0)::bigint
  into v_standard_reference_total
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='standard';

  if v_standard_reference_total<=0 then
    select coalesce(max(greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))),0)::bigint
    into v_standard_reference_total
    from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered';
  end if;

  for v_offer in
    select o.*, sc.name as company_name
    from public.club_sponsor_offers o
    join public.sponsor_companies sc on sc.id=o.company_id
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
    order by o.created_at,o.id
  loop
    v_rotation_stamp:=coalesce(v_offer.metadata->>'last_rotated_game_month','')||':'||coalesce(v_offer.metadata->>'last_rotated_game_day','');
    if v_rotation_stamp=':' then v_rotation_stamp:='none'; end if;
    v_stored_rotation_stamp:=coalesce(v_offer.metadata->>'economic_model_v5_rotation_stamp','none');

    if v_rotation_stamp<>'none'
       and v_rotation_stamp is distinct from v_stored_rotation_stamp then
      -- A genuinely rotated offer has a new raw guarantee + bonus base.
      v_base_total:=greatest(0,
        coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)
        +coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0));
    elsif coalesce(v_offer.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$' then
      -- Reuse the persisted raw base for an unchanged offer; never grow an
      -- already-grown full-season amount again on repeated finalization.
      v_base_total:=(v_offer.metadata->>'economic_model_v5_base_contract_total')::bigint;
    else
      v_base_total:=greatest(0,
        coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)
        +coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0));
    end if;

    if coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then
      v_uplift:=coalesce(v_offer.naming_rights_uplift_pct,0);
      if v_uplift<30 or v_uplift>50 then
        v_uplift:=30+(((('x'||substr(md5(v_offer.id::text||'|naming-uplift-v5'),1,8))::bit(32)::bigint)%2001)::numeric/100.0);
      end if;
      v_full_total:=round(v_standard_reference_total::numeric*(1+v_uplift/100.0))::bigint;
      v_guarantee_share:=78+(((('x'||substr(md5(v_offer.id::text||'|naming-guarantee-share-v5'),1,8))::bit(32)::bigint)%601)::numeric/100.0);
    else
      v_uplift:=0;
      v_full_total:=v_base_total;
      v_guarantee_share:=65+(((('x'||substr(md5(v_offer.id::text||'|standard-guarantee-share-v5'),1,8))::bit(32)::bigint)%1001)::numeric/100.0);
    end if;
    -- Compound annual sponsor growth, applied once to the raw season offer total.
    -- v_base_total remains unscaled so refreshes never compound repeatedly.
    v_full_total:=round(v_full_total::numeric*power(1.05::numeric,greatest(0,p_season-1)))::bigint;

    v_guarantee_share:=greatest(0,least(100,v_guarantee_share));
    v_bonus_share:=100-v_guarantee_share;
    v_full_guaranteed:=floor(v_full_total::numeric*v_guarantee_share/100.0)::bigint;
    v_full_bonus:=greatest(0,v_full_total-v_full_guaranteed);

    v_factor:=greatest(0.01,least(1.0,coalesce(v_offer.proration_factor,
      case when coalesce(v_offer.coverage_months,0)>0 then v_offer.coverage_months::numeric/12.0 else 1.0 end)));
    v_current_total:=round(v_full_total::numeric*v_factor)::bigint;
    v_current_guaranteed:=floor(v_full_guaranteed::numeric*v_factor)::bigint;
    v_current_bonus:=greatest(0,v_current_total-v_current_guaranteed);
    v_monthly:=case when coalesce(v_offer.coverage_months,0)>0
      then floor(v_current_guaranteed::numeric/v_offer.coverage_months)::bigint else v_current_guaranteed end;

    update public.club_sponsor_offers o
    set naming_rights_uplift_pct=v_uplift,
        full_season_guaranteed_amount=v_full_guaranteed,
        full_season_bonus_pool_amount=v_full_bonus,
        guaranteed_amount=v_current_guaranteed,
        bonus_pool_amount=v_current_bonus,
        monthly_amount=v_monthly,
        metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
          'economic_model_version','v6_annual_growth_5pct',
          'economic_model_v5_base_contract_total',v_base_total,
          'annual_growth_rate_pct',5,
          'annual_growth_factor',power(1.05::numeric,greatest(0,p_season-1)),
          'economic_model_v5_rotation_stamp',v_rotation_stamp,
          'full_season_contract_total_value',v_full_total,
          'contract_total_value',v_current_total,
          'guaranteed_share_pct',round(v_guarantee_share,2),
          'bonus_share_pct',round(v_bonus_share,2),
          'guaranteed_amount',v_current_guaranteed,
          'bonus_pool_amount',v_current_bonus,
          'naming_rights_reference_standard_total',v_standard_reference_total,
          'naming_rights_uplift_pct',v_uplift,
          'bonus_balance_policy','scaled_objectives_approx_90k_each',
          'economics_refreshed_at',now())||case
            when coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then jsonb_build_object(
              'deal_type','naming_rights','main_sponsor_deal_type','naming_rights',
              'requires_team_name_change',true,
              'season_display_name',v_offer.company_name||' Team',
              'naming_rights_display_name',v_offer.company_name||' Team',
              'full_display_name',v_offer.company_name||' Team ('||v_club.name||')',
              'team_name_preview',v_offer.company_name||' Team ('||v_club.name||')',
              'branding_locked_fields',jsonb_build_array('name','primary_color','secondary_color'),
              'naming_rights_policy_version','v5_standard_reference_30_50',
              'naming_rights_minimum_premium_pct',30,
              'naming_rights_maximum_premium_pct',50)
            else jsonb_build_object('deal_type','standard','main_sponsor_deal_type','standard','requires_team_name_change',false) end
    where o.id=v_offer.id;
  end loop;

  for v_offer in
    select o.id from public.club_sponsor_offers o
    where o.club_id=p_club_id and o.season_number=p_season
      and o.sponsor_kind='main' and o.status='offered'
  loop
    v_preview:=public.sponsor_build_offer_preview_objectives_v3(v_offer.id);
    select coalesce(sum((x.value->>'estimated_reward_amount')::bigint),0)::bigint
    into v_preview_total from jsonb_array_elements(coalesce(v_preview,'[]'::jsonb)) as x(value);
    update public.club_sponsor_offers o
    set metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
      'preview_objectives',coalesce(v_preview,'[]'::jsonb),
      'preview_objectives_version','v3_scaled_exact_races',
      'preview_objective_count',jsonb_array_length(coalesce(v_preview,'[]'::jsonb)),
      'preview_objective_total_reward',v_preview_total,
      'preview_objectives_match_bonus_pool',v_preview_total=coalesce(o.bonus_pool_amount,0),
      'preview_objectives_refreshed_at',now())
    where o.id=v_offer.id;
    v_previewed:=v_previewed+1;
  end loop;

  return coalesce(v_base,'{}'::jsonb)||jsonb_build_object(
    'economic_model_version','v6_annual_growth_5pct',
    'naming_policy_version','v5_standard_reference_30_50',
    'standard_reference_total',v_standard_reference_total,
    'desired_naming_rights',v_desired_naming,
    'fixed_naming_rights',v_fixed_naming,
    'auto_naming_rights_prepared',v_auto_naming,
    'standard_guarantee_share_range',jsonb_build_array(65,75),
    'naming_guarantee_share_range',jsonb_build_array(78,84),
    'preview_policy_version','v3_scaled_exact_races',
    'offers_previewed',v_previewed);
end;
$function$;

CREATE OR REPLACE FUNCTION public.sponsor_generate_offers_core_v1(p_club_id uuid, p_force boolean DEFAULT false)
 RETURNS TABLE(season_number integer, game_month integer, coverage_months integer, proration_factor numeric, inserted_count integer, main_offers integer, secondary_offers integer, technical_offers integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_owner_user_id uuid;
  v_club_tier public.club_tier;
  v_club_country_code text;
  v_club_group_code text;

  v_season integer;
  v_game_month integer;
  v_coverage_months integer;
  v_proration_factor numeric(8,4);

  v_target_main integer := 0;
  v_target_secondary integer := 0;
  v_target_technical integer := 0;

  v_inserted_count integer := 0;
  v_main_offers integer := 0;
  v_secondary_offers integer := 0;
  v_technical_offers integer := 0;

  v_signed_secondary_count integer := 0;

  v_full_guaranteed bigint := 0;
  v_full_bonus bigint := 0;
  v_guaranteed bigint := 0;
  v_bonus bigint := 0;
  v_monthly bigint := 0;
  v_discount numeric(5,2) := null;
  v_preview_count integer := 0;

  v_offer_expires_at date;
  v_notification_title text;
  v_notification_message text;

  r record;
begin
  IF public.get_current_season_number()=1 THEN
declare
  v_owner_user_id uuid;
  v_club_tier public.club_tier;
  v_club_country_code text;
  v_club_group_code text;

  v_season integer;
  v_game_month integer;
  v_coverage_months integer;
  v_proration_factor numeric(8,4);

  v_target_main integer := 0;
  v_target_secondary integer := 0;
  v_target_technical integer := 0;

  v_inserted_count integer := 0;
  v_main_offers integer := 0;
  v_secondary_offers integer := 0;
  v_technical_offers integer := 0;

  v_signed_secondary_count integer := 0;

  v_full_guaranteed bigint := 0;
  v_full_bonus bigint := 0;
  v_guaranteed bigint := 0;
  v_bonus bigint := 0;
  v_monthly bigint := 0;
  v_discount numeric(5,2) := null;
  v_preview_count integer := 0;

  v_offer_expires_at date;
  v_notification_title text;
  v_notification_message text;

  r record;
begin
  if p_club_id is null then
    raise exception 'p_club_id is required';
  end if;

  if auth.role() <> 'service_role' and auth.uid() is null then
    raise exception 'You must be authenticated';
  end if;

  select
    c.owner_user_id,
    c.club_tier,
    upper(c.country_code)
  into
    v_owner_user_id,
    v_club_tier,
    v_club_country_code
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
  limit 1;

  if v_owner_user_id is null then
    raise exception 'Club not found or deleted';
  end if;

  if auth.role() <> 'service_role' and v_owner_user_id <> auth.uid() then
    raise exception 'You do not own this club';
  end if;

  select cgm.group_code
  into v_club_group_code
  from public.country_market_group_members cgm
  where upper(cgm.country_code) = v_club_country_code
  limit 1;

  v_season := public.get_current_season_number();
  v_game_month := public.get_current_game_month();
  v_coverage_months := greatest(1, 13 - v_game_month);
  v_proration_factor := round((v_coverage_months::numeric / 12.0), 4);
  v_offer_expires_at := public.get_game_date_for_season_end(v_season);

  if not p_force and exists (
    select 1
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
  ) then
    return query
    select
      v_season,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      0 as inserted_count,
      count(*) filter (where o.sponsor_kind = 'main' and o.status = 'offered')::integer as main_offers,
      count(*) filter (where o.sponsor_kind = 'secondary' and o.status = 'offered')::integer as secondary_offers,
      count(*) filter (where o.sponsor_kind = 'technical' and o.status = 'offered')::integer as technical_offers
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season;
    return;
  end if;

  if p_force then
    delete from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status <> 'accepted';
  end if;

  case v_club_tier
    when 'worldteam' then
      v_target_main := 15;
      v_target_secondary := 7;
      v_target_technical := 6;
    when 'proteam' then
      v_target_main := 10;
      v_target_secondary := 7;
      v_target_technical := 4;
    when 'continental' then
      v_target_main := 6;
      v_target_secondary := 7;
      v_target_technical := 2;
    when 'amateur' then
      v_target_main := 3;
      v_target_secondary := 7;
      v_target_technical := 1;
    else
      v_target_main := 0;
      v_target_secondary := 0;
      v_target_technical := 0;
  end case;

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'main'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_main := 0;
  end if;

  select count(*)
  into v_signed_secondary_count
  from public.club_sponsors s
  where s.club_id = p_club_id
    and s.season_number = v_season
    and s.sponsor_kind = 'secondary'
    and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive');

  v_target_secondary := greatest(0, v_target_secondary - v_signed_secondary_count);

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'technical'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_technical := 0;
  end if;

  -- MAIN
  for r in
    with candidates as (
      select
        sc.id,
        sc.name,
        sc.country_code,
        sc.logo_url,
        sponsor_cgm.group_code as sponsor_group_code,
        case
          when upper(sc.country_code) = v_club_country_code then 0
          when v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code then 1
          when v_club_tier = 'worldteam' then 2
          else 9
        end as priority_bucket
      from public.sponsor_companies sc
      left join public.country_market_group_members sponsor_cgm
        on upper(sponsor_cgm.country_code) = upper(sc.country_code)
      where sc.is_active = true
        and sc.sponsor_kind = 'main'
        and not exists (
          select 1
          from public.club_sponsors s
          where s.club_id = p_club_id
            and s.season_number = v_season
            and s.company_id = sc.id
        )
        and not exists (
          select 1
          from public.club_sponsor_offers o
          where o.club_id = p_club_id
            and o.season_number = v_season
            and o.company_id = sc.id
        )
        and (
          upper(sc.country_code) = v_club_country_code
          or (v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code)
          or v_club_tier = 'worldteam'
        )
    )
    select
      c.id,
      c.name,
      c.country_code,
      c.logo_url,
      c.priority_bucket
    from candidates c
    where c.priority_bucket < 9
    order by c.priority_bucket asc, random()
    limit v_target_main
  loop
    v_discount := null;

    -- UPDATED MAIN RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (105000 - 45000 + 1) + 45000)::bigint;
        v_full_bonus := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_full_bonus := floor(random() * (120000 - 45000 + 1) + 45000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (540000 - 270000 + 1) + 270000)::bigint;
        v_full_bonus := floor(random() * (360000 - 180000 + 1) + 180000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (1800000 - 750000 + 1) + 750000)::bigint;
        v_full_bonus := floor(random() * (1350000 - 450000 + 1) + 450000)::bigint;
      else
        v_full_guaranteed := 0;
        v_full_bonus := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := round(v_full_bonus::numeric * v_proration_factor, 0)::bigint;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    v_preview_count := case
      when v_coverage_months >= 9 then 3
      when v_coverage_months >= 5 then 2
      else 1
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'main',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      v_full_bonus,
      v_guaranteed,
      v_bonus,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'preview_objective_count', v_preview_count,
        'market_priority_bucket', r.priority_bucket,
        'market_match', case r.priority_bucket
          when 0 then 'same_country'
          when 1 then 'same_group'
          when 2 then 'worldwide_worldteam'
          else 'other'
        end,
        'preview_focus', case v_club_tier
          when 'amateur' then jsonb_build_array(
            'Build local visibility in sponsor market'
          )
          when 'continental' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish top 10 in sponsor-connected events'
          )
          when 'proteam' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish on podium in sponsor-connected events',
            'Take a strong result in sponsor-connected tours'
          )
          when 'worldteam' then jsonb_build_array(
            'Multiple starts in sponsor market',
            'Win or podium in sponsor-connected events',
            'Multiple top-5 results in sponsor-market events'
          )
          else jsonb_build_array()
        end
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_main_offers := v_main_offers + 1;
  end loop;

  -- SECONDARY
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'secondary'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_secondary
  loop
    v_discount := null;
    v_full_bonus := 0;

    -- UPDATED SECONDARY RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (60000 - 24000 + 1) + 24000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (135000 - 60000 + 1) + 60000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (360000 - 150000 + 1) + 150000)::bigint;
      else
        v_full_guaranteed := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'secondary',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'shared_global_secondary_pool'
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_secondary_offers := v_secondary_offers + 1;
  end loop;

  -- TECHNICAL
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'technical'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_technical
  loop
    v_full_bonus := 0;

    -- UPDATED TECHNICAL RANGES
    case v_club_tier
      when 'continental' then
        v_full_guaranteed := floor(random() * (30000 - 12000 + 1) + 12000)::bigint;
        v_discount := round((5 + random() * 3)::numeric, 2);
      when 'proteam' then
        v_full_guaranteed := floor(random() * (75000 - 30000 + 1) + 30000)::bigint;
        v_discount := round((8 + random() * 4)::numeric, 2);
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_discount := round((10 + random() * 5)::numeric, 2);
      else
        v_full_guaranteed := 0;
        v_discount := null;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'technical',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      v_discount,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'worldwide_technical_pool'
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_technical_offers := v_technical_offers + 1;
  end loop;

  if v_inserted_count > 0 and v_owner_user_id is not null then
    v_notification_title := format('Sponsor offers ready for season %s', v_season);
    v_notification_message := 'New sponsor offers are available for your team. Choose your sponsors for the current season.';

    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'SPONSOR_SELECTION_REQUIRED',
      v_notification_title,
      v_notification_message,
      '/dashboard/finance',
      jsonb_build_object(
        'club_id', p_club_id,
        'season_number', v_season,
        'game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'inserted_count', v_inserted_count,
        'main_offers', v_main_offers,
        'secondary_offers', v_secondary_offers,
        'technical_offers', v_technical_offers
      )
    );
  end if;

  return query
  select
    v_season,
    v_game_month,
    v_coverage_months,
    v_proration_factor,
    v_inserted_count,
    v_main_offers,
    v_secondary_offers,
    v_technical_offers;
end;
    RETURN; -- RETURN QUERY appends rows but does not exit the function.
  END IF;
  if p_club_id is null then
    raise exception 'p_club_id is required';
  end if;

  if auth.role() <> 'service_role' and auth.uid() is null then
    raise exception 'You must be authenticated';
  end if;

  select
    c.owner_user_id,
    c.club_tier,
    upper(c.country_code)
  into
    v_owner_user_id,
    v_club_tier,
    v_club_country_code
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
  limit 1;

  if v_owner_user_id is null then
    raise exception 'Club not found or deleted';
  end if;

  if auth.role() <> 'service_role' and v_owner_user_id <> auth.uid() then
    raise exception 'You do not own this club';
  end if;

  select cgm.group_code
  into v_club_group_code
  from public.country_market_group_members cgm
  where upper(cgm.country_code) = v_club_country_code
  limit 1;

  v_season := public.get_current_season_number();
  v_game_month := public.get_current_game_month();
  v_coverage_months := greatest(1, 13 - v_game_month);
  v_proration_factor := round((v_coverage_months::numeric / 12.0), 4);
  v_offer_expires_at := public.get_game_date_for_season_end(v_season);

  if not p_force and exists (
    select 1
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
  ) then
    return query
    select
      v_season,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      0 as inserted_count,
      count(*) filter (where o.sponsor_kind = 'main' and o.status = 'offered')::integer as main_offers,
      count(*) filter (where o.sponsor_kind = 'secondary' and o.status = 'offered')::integer as secondary_offers,
      count(*) filter (where o.sponsor_kind = 'technical' and o.status = 'offered')::integer as technical_offers
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season;
    return;
  end if;

  if p_force then
    delete from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status <> 'accepted';
  end if;

  case v_club_tier
    when 'worldteam' then
      v_target_main := 15;
      v_target_secondary := 7;
      v_target_technical := 6;
    when 'proteam' then
      v_target_main := 10;
      v_target_secondary := 7;
      v_target_technical := 4;
    when 'continental' then
      v_target_main := 6;
      v_target_secondary := 7;
      v_target_technical := 2;
    when 'amateur' then
      v_target_main := 3;
      v_target_secondary := 7;
      v_target_technical := 1;
    else
      v_target_main := 0;
      v_target_secondary := 0;
      v_target_technical := 0;
  end case;

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'main'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_main := 0;
  end if;

  select count(*)
  into v_signed_secondary_count
  from public.club_sponsors s
  where s.club_id = p_club_id
    and s.season_number = v_season
    and s.sponsor_kind = 'secondary'
    and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive');

  v_target_secondary := greatest(0, v_target_secondary - v_signed_secondary_count);

  if exists (
    select 1
    from public.club_sponsors s
    where s.club_id = p_club_id
      and s.season_number = v_season
      and s.sponsor_kind = 'technical'
      and coalesce(s.status, 'active') not in ('expired', 'ended', 'terminated', 'inactive')
  ) then
    v_target_technical := 0;
  end if;

  -- MAIN
  for r in
    with candidates as (
      select
        sc.id,
        sc.name,
        sc.country_code,
        sc.logo_url,
        sponsor_cgm.group_code as sponsor_group_code,
        case
          when upper(sc.country_code) = v_club_country_code then 0
          when v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code then 1
          when v_club_tier = 'worldteam' then 2
          else 9
        end as priority_bucket
      from public.sponsor_companies sc
      left join public.country_market_group_members sponsor_cgm
        on upper(sponsor_cgm.country_code) = upper(sc.country_code)
      where sc.is_active = true
        and sc.sponsor_kind = 'main'
        and not exists (
          select 1
          from public.club_sponsors s
          where s.club_id = p_club_id
            and s.season_number = v_season
            and s.company_id = sc.id
        )
        and not exists (
          select 1
          from public.club_sponsor_offers o
          where o.club_id = p_club_id
            and o.season_number = v_season
            and o.company_id = sc.id
        )
        and (
          upper(sc.country_code) = v_club_country_code
          or (v_club_group_code is not null and sponsor_cgm.group_code = v_club_group_code)
          or v_club_tier = 'worldteam'
        )
    )
    select
      c.id,
      c.name,
      c.country_code,
      c.logo_url,
      c.priority_bucket
    from candidates c
    where c.priority_bucket < 9
    order by c.priority_bucket asc, random()
    limit v_target_main
  loop
    v_discount := null;

    -- UPDATED MAIN RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (105000 - 45000 + 1) + 45000)::bigint;
        v_full_bonus := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_full_bonus := floor(random() * (120000 - 45000 + 1) + 45000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (540000 - 270000 + 1) + 270000)::bigint;
        v_full_bonus := floor(random() * (360000 - 180000 + 1) + 180000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (1800000 - 750000 + 1) + 750000)::bigint;
        v_full_bonus := floor(random() * (1350000 - 450000 + 1) + 450000)::bigint;
      else
        v_full_guaranteed := 0;
        v_full_bonus := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := round(v_full_bonus::numeric * v_proration_factor, 0)::bigint;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    v_preview_count := case
      when v_coverage_months >= 9 then 3
      when v_coverage_months >= 5 then 2
      else 1
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'main',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      v_full_bonus,
      v_guaranteed,
      v_bonus,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'preview_objective_count', v_preview_count,
        'market_priority_bucket', r.priority_bucket,
        'market_match', case r.priority_bucket
          when 0 then 'same_country'
          when 1 then 'same_group'
          when 2 then 'worldwide_worldteam'
          else 'other'
        end,
        'preview_focus', case v_club_tier
          when 'amateur' then jsonb_build_array(
            'Build local visibility in sponsor market'
          )
          when 'continental' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish top 10 in sponsor-connected events'
          )
          when 'proteam' then jsonb_build_array(
            'Start races in sponsor country or group',
            'Finish on podium in sponsor-connected events',
            'Take a strong result in sponsor-connected tours'
          )
          when 'worldteam' then jsonb_build_array(
            'Multiple starts in sponsor market',
            'Win or podium in sponsor-connected events',
            'Multiple top-5 results in sponsor-market events'
          )
          else jsonb_build_array()
        end
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_main_offers := v_main_offers + 1;
  end loop;

  -- SECONDARY
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'secondary'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_secondary
  loop
    v_discount := null;
    v_full_bonus := 0;

    -- UPDATED SECONDARY RANGES
    case v_club_tier
      when 'amateur' then
        v_full_guaranteed := floor(random() * (36000 - 15000 + 1) + 15000)::bigint;
      when 'continental' then
        v_full_guaranteed := floor(random() * (60000 - 24000 + 1) + 24000)::bigint;
      when 'proteam' then
        v_full_guaranteed := floor(random() * (135000 - 60000 + 1) + 60000)::bigint;
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (360000 - 150000 + 1) + 150000)::bigint;
      else
        v_full_guaranteed := 0;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'secondary',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      null,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'shared_global_secondary_pool'
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_secondary_offers := v_secondary_offers + 1;
  end loop;

  -- TECHNICAL
  for r in
    select
      sc.id,
      sc.name,
      sc.country_code,
      sc.logo_url
    from public.sponsor_companies sc
    where sc.is_active = true
      and sc.sponsor_kind = 'technical'
      and not exists (
        select 1
        from public.club_sponsors s
        where s.club_id = p_club_id
          and s.season_number = v_season
          and s.company_id = sc.id
      )
      and not exists (
        select 1
        from public.club_sponsor_offers o
        where o.club_id = p_club_id
          and o.season_number = v_season
          and o.company_id = sc.id
      )
    order by random()
    limit v_target_technical
  loop
    v_full_bonus := 0;

    -- UPDATED TECHNICAL RANGES
    case v_club_tier
      when 'continental' then
        v_full_guaranteed := floor(random() * (30000 - 12000 + 1) + 12000)::bigint;
        v_discount := round((5 + random() * 3)::numeric, 2);
      when 'proteam' then
        v_full_guaranteed := floor(random() * (75000 - 30000 + 1) + 30000)::bigint;
        v_discount := round((8 + random() * 4)::numeric, 2);
      when 'worldteam' then
        v_full_guaranteed := floor(random() * (180000 - 75000 + 1) + 75000)::bigint;
        v_discount := round((10 + random() * 5)::numeric, 2);
      else
        v_full_guaranteed := 0;
        v_discount := null;
    end case;

    v_guaranteed := round(v_full_guaranteed::numeric * v_proration_factor, 0)::bigint;
    v_bonus := 0;
    v_monthly := case
      when v_coverage_months > 0 then round(v_guaranteed::numeric / v_coverage_months, 0)::bigint
      else v_guaranteed
    end;

    insert into public.club_sponsor_offers (
      club_id,
      season_number,
      company_id,
      sponsor_kind,
      slot_no,
      generated_game_month,
      coverage_months,
      proration_factor,
      full_season_guaranteed_amount,
      full_season_bonus_pool_amount,
      guaranteed_amount,
      bonus_pool_amount,
      monthly_amount,
      technical_discount_pct,
      status,
      expires_at,
      metadata
    )
    values (
      p_club_id,
      v_season,
      r.id,
      'technical',
      null,
      v_game_month,
      v_coverage_months,
      v_proration_factor,
      v_full_guaranteed,
      0,
      v_guaranteed,
      0,
      v_monthly,
      v_discount,
      'offered',
      v_offer_expires_at,
      jsonb_build_object(
        'company_name', r.name,
        'company_country_code', r.country_code,
        'logo_url', r.logo_url,
        'club_tier', v_club_tier::text,
        'generated_game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'proration_factor', v_proration_factor,
        'pool_model', 'worldwide_technical_pool',
        'annual_growth_rate_pct', 5,
        'annual_growth_factor', power(1.05::numeric,greatest(0,v_season-1))
      )
    );

    v_inserted_count := v_inserted_count + 1;
    v_technical_offers := v_technical_offers + 1;
  end loop;

  if v_inserted_count > 0 and v_owner_user_id is not null then
    v_notification_title := format('Sponsor offers ready for season %s', v_season);
    v_notification_message := 'New sponsor offers are available for your team. Choose your sponsors for the current season.';

    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'SPONSOR_SELECTION_REQUIRED',
      v_notification_title,
      v_notification_message,
      '/dashboard/finance',
      jsonb_build_object(
        'club_id', p_club_id,
        'season_number', v_season,
        'game_month', v_game_month,
        'coverage_months', v_coverage_months,
        'inserted_count', v_inserted_count,
        'main_offers', v_main_offers,
        'secondary_offers', v_secondary_offers,
        'technical_offers', v_technical_offers
      )
    );
  end if;

  return query
  select
    v_season,
    v_game_month,
    v_coverage_months,
    v_proration_factor,
    v_inserted_count,
    v_main_offers,
    v_secondary_offers,
    v_technical_offers;
end;
$function$;

CREATE OR REPLACE FUNCTION public.sponsor_technical_offer_annual_growth_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_tier text;
  v_min bigint;
  v_max bigint;
  v_growth_factor numeric;
  v_factor numeric;
  v_coverage integer;
  v_raw_base bigint;
begin
  IF new.season_number=1 THEN RETURN NEW; END IF;
  if new.sponsor_kind <> 'technical' or new.status <> 'offered' then
    return new;
  end if;

  select c.club_tier::text into v_tier
  from public.clubs c where c.id=new.club_id;
  if v_tier is null then return new; end if;

  case v_tier
    when 'continental' then v_min:=12000; v_max:=30000;
    when 'proteam' then v_min:=30000; v_max:=75000;
    when 'worldteam' then v_min:=75000; v_max:=180000;
    else return new;
  end case;

  v_growth_factor:=power(1.05::numeric,greatest(0,new.season_number-1));
  if tg_op='INSERT' then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount
     or new.last_refreshed_game_month is distinct from old.last_refreshed_game_month
     or new.last_refreshed_game_day is distinct from old.last_refreshed_game_day then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(new.metadata->>'technical_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(new.metadata->>'technical_annual_growth_base_amount')::bigint;
  else
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  end if;

  if v_raw_base<v_min or v_raw_base>v_max then
    case v_tier
      when 'continental' then v_raw_base:=floor(random()*(30000-12000+1)+12000)::bigint;
      when 'proteam' then v_raw_base:=floor(random()*(75000-30000+1)+30000)::bigint;
      when 'worldteam' then v_raw_base:=floor(random()*(180000-75000+1)+75000)::bigint;
    end case;
  end if;
  v_min:=round(v_min::numeric*v_growth_factor)::bigint;
  v_max:=round(v_max::numeric*v_growth_factor)::bigint;

  new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  v_factor:=greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage:=greatest(1,coalesce(new.coverage_months,12));
  new.full_season_bonus_pool_amount:=0;
  new.guaranteed_amount:=round(new.full_season_guaranteed_amount::numeric*v_factor)::bigint;
  new.bonus_pool_amount:=0;
  new.monthly_amount:=round(new.guaranteed_amount::numeric/v_coverage)::bigint;
  new.metadata:=coalesce(new.metadata,'{}'::jsonb)||jsonb_build_object(
    'technical_economic_model_version','v2_annual_growth_5pct_raw_base',
    'technical_annual_growth_base_amount',v_raw_base,
    'technical_full_season_min',v_min,
    'technical_full_season_max',v_max,
    'annual_growth_rate_pct',5,
    'annual_growth_factor',v_growth_factor,
    'technical_growth_guard_applied_at',now()
  );
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.sponsor_secondary_offer_balance_guard_v2()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_tier text;
  v_min bigint;
  v_max bigint;
  v_factor numeric;
  v_growth_factor numeric;
  v_coverage integer;
  v_raw_base bigint;
begin
  IF new.season_number=1 THEN
declare
  v_tier text;
  v_min bigint;
  v_max bigint;
  v_factor numeric;
  v_coverage integer;
begin
  if new.sponsor_kind <> 'secondary' or new.status <> 'offered' then
    return new;
  end if;

  select c.club_tier::text into v_tier
  from public.clubs c
  where c.id=new.club_id;

  if v_tier is null then
    return new;
  end if;

  select b.min_amount,b.max_amount into v_min,v_max
  from public.sponsor_secondary_full_guaranteed_bounds_v2(v_tier) b;

  if coalesce(v_max,0)<=0 then
    return new;
  end if;

  if new.full_season_guaranteed_amount is null
     or new.full_season_guaranteed_amount < v_min
     or new.full_season_guaranteed_amount > v_max then
    new.full_season_guaranteed_amount := public.sponsor_roll_secondary_full_guaranteed(v_tier);
  end if;

  v_factor := greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage := greatest(1,coalesce(new.coverage_months,12));

  new.full_season_bonus_pool_amount := 0;
  new.guaranteed_amount := round(new.full_season_guaranteed_amount::numeric * v_factor)::bigint;
  new.bonus_pool_amount := 0;
  new.monthly_amount := round(new.guaranteed_amount::numeric / v_coverage)::bigint;
  new.metadata := coalesce(new.metadata,'{}'::jsonb) || jsonb_build_object(
    'secondary_economic_model_version','v2_rebalanced_tier_ranges',
    'secondary_full_season_min',v_min,
    'secondary_full_season_max',v_max,
    'secondary_balance_guard_applied_at',now()
  );

  return new;
end;
  END IF;
  if new.sponsor_kind <> 'secondary' or new.status <> 'offered' then
    return new;
  end if;

  select c.club_tier::text into v_tier
  from public.clubs c
  where c.id=new.club_id;
  if v_tier is null then return new; end if;

  select b.min_amount,b.max_amount into v_min,v_max
  from public.sponsor_secondary_full_guaranteed_bounds_v2(v_tier) b;
  if coalesce(v_max,0)<=0 then return new; end if;

  v_growth_factor:=power(1.05::numeric,greatest(0,new.season_number-1));

  -- Capture a new raw amount only on insert or a genuine rotation. On ordinary
  -- refresh/finalization updates, reuse the persisted raw base and never grow
  -- an already-grown amount a second time.
  if tg_op='INSERT' then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount
     or new.last_refreshed_game_month is distinct from old.last_refreshed_game_month
     or new.last_refreshed_game_day is distinct from old.last_refreshed_game_day then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(new.metadata->>'secondary_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(new.metadata->>'secondary_annual_growth_base_amount')::bigint;
  else
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  end if;

  new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  v_min:=round(v_min::numeric*v_growth_factor)::bigint;
  v_max:=round(v_max::numeric*v_growth_factor)::bigint;

  -- Guard the raw contract against unexpected out-of-band source values.
  if new.full_season_guaranteed_amount<v_min or new.full_season_guaranteed_amount>v_max then
    v_raw_base:=public.sponsor_roll_secondary_full_guaranteed(v_tier);
    new.full_season_guaranteed_amount:=round(v_raw_base::numeric*v_growth_factor)::bigint;
  end if;

  v_factor:=greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage:=greatest(1,coalesce(new.coverage_months,12));
  new.full_season_bonus_pool_amount:=0;
  new.guaranteed_amount:=round(new.full_season_guaranteed_amount::numeric*v_factor)::bigint;
  new.bonus_pool_amount:=0;
  new.monthly_amount:=round(new.guaranteed_amount::numeric/v_coverage)::bigint;
  new.metadata:=coalesce(new.metadata,'{}'::jsonb)||jsonb_build_object(
    'secondary_economic_model_version','v4_annual_growth_5pct_raw_base',
    'secondary_annual_growth_base_amount',v_raw_base,
    'secondary_full_season_min',v_min,
    'secondary_full_season_max',v_max,
    'annual_growth_rate_pct',5,
    'annual_growth_factor',v_growth_factor,
    'secondary_balance_guard_applied_at',now()
  );
  return new;
end;
$function$;


CREATE TEMP TABLE qa_countries(code text PRIMARY KEY,name text);
INSERT INTO qa_countries VALUES ('DE','Germany'),('RS','Serbia'),('FR','France'),('US','United States'),('BR','Brazil'),('SE','Sweden'),('ZA','South Africa'),('EG','Egypt'),('IN','India'),('JP','Japan'),('AU','Australia'),('KZ','Kazakhstan');
INSERT INTO public.countries(code,name,is_selectable) SELECT code,name,true FROM qa_countries ON CONFLICT DO NOTHING;
INSERT INTO public.race_category_rules SELECT * FROM jsonb_populate_recordset(NULL::public.race_category_rules,'[{"race_class_code":"2.UWT","display_name":"UWT Stage Race","race_format":"stage_race","target_teams":20,"min_teams":16,"max_teams":22,"min_riders_per_team":6,"max_riders_per_team":8,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":900000,"prize_fund_max_cash":1350000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"1.UWT","display_name":"UWT One-Day Race","race_format":"one_day","target_teams":22,"min_teams":16,"max_teams":25,"min_riders_per_team":6,"max_riders_per_team":7,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":250000,"prize_fund_max_cash":400000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"2.Pro","display_name":"Pro Stage Race","race_format":"stage_race","target_teams":16,"min_teams":12,"max_teams":20,"min_riders_per_team":5,"max_riders_per_team":7,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":320000,"prize_fund_max_cash":520000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"1.Pro","display_name":"Pro One-Day Race","race_format":"one_day","target_teams":18,"min_teams":12,"max_teams":22,"min_riders_per_team":5,"max_riders_per_team":7,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":120000,"prize_fund_max_cash":230000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"2.HC","display_name":"HC Stage Race","race_format":"stage_race","target_teams":16,"min_teams":12,"max_teams":20,"min_riders_per_team":5,"max_riders_per_team":7,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":280000,"prize_fund_max_cash":460000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"1.HC","display_name":"HC One-Day Race","race_format":"one_day","target_teams":18,"min_teams":12,"max_teams":22,"min_riders_per_team":5,"max_riders_per_team":7,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":100000,"prize_fund_max_cash":200000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"2.1","display_name":"Class 2.1 Stage Race","race_format":"stage_race","target_teams":14,"min_teams":10,"max_teams":18,"min_riders_per_team":5,"max_riders_per_team":6,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":140000,"prize_fund_max_cash":260000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"1.1","display_name":"Class 1.1 One-Day Race","race_format":"one_day","target_teams":16,"min_teams":10,"max_teams":20,"min_riders_per_team":4,"max_riders_per_team":6,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":45000,"prize_fund_max_cash":90000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"2.2","display_name":"Class 2.2 Stage Race","race_format":"stage_race","target_teams":12,"min_teams":8,"max_teams":16,"min_riders_per_team":4,"max_riders_per_team":6,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":60000,"prize_fund_max_cash":120000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"},{"race_class_code":"1.2","display_name":"Class 1.2 One-Day Race","race_format":"one_day","target_teams":14,"min_teams":8,"max_teams":18,"min_riders_per_team":4,"max_riders_per_team":6,"application_open_days_before":90,"application_close_days_before":3,"prize_fund_min_cash":15000,"prize_fund_max_cash":45000,"ranking_points_enabled":true,"created_at":"2026-05-26 07:37:54.841172+00","updated_at":"2026-05-26 07:37:54.841172+00"}]'::jsonb) ON CONFLICT DO NOTHING;
-- Synthetic source calendar, reference category rules seeded.
DO $$ DECLARE rid uuid; sid uuid; i int; d date; cat text; BEGIN
FOR i IN 1..3 LOOP
rid:=gen_random_uuid(); sid:=gen_random_uuid(); d:=make_date(2000,4+i,15); cat:=(ARRAY['1.UWT','1.1','1.2'])[i];
INSERT INTO public.races(id,name,start_date,end_date,country_code,host_city,category,race_type,is_stage_race,stage_count,status) VALUES(rid,'Annual QA Classic '||i,d,d,'DE','Berlin',cat,'one_day',false,1,'scheduled');
INSERT INTO public.race_stages(id,race_id,stage_number,stage_date,name,start_city,finish_city,host_city,host_country_code,distance_km,terrain_type,finish_type,flat_pct,hilly_pct,mountain_pct,cobbled_pct,elevation_gain_m,profile_type,stage_format) VALUES(sid,rid,1,d,'QA Stage','Berlin','Berlin','Berlin','DE',150,'hilly','flat_finish',60,40,0,0,1200,'puncheur','road_race');
INSERT INTO public.race_stage_profile_details(stage_id,race_id,stage_title,route_label,distance_km,elevation_gain_m,terrain_type,profile_type) VALUES(sid,rid,'QA Stage','Berlin - Berlin',150,1200,'hilly','puncheur') ON CONFLICT(stage_id) DO NOTHING;
INSERT INTO public.race_entry_rules(race_id,race_class_code,target_teams,min_teams,max_teams,min_riders_per_team,max_riders_per_team,prize_fund_cash,race_season_number,race_start_month_number,race_start_day_number) SELECT rid,cat,target_teams,min_teams,max_teams,min_riders_per_team,max_riders_per_team,prize_fund_min_cash,1,extract(month from d)::int,15 FROM public.race_category_rules WHERE race_class_code=cat ON CONFLICT(race_id) DO NOTHING;
END LOOP;
IF (SELECT count(*) FROM public.races WHERE name LIKE 'Annual QA Classic %')<>3 OR (SELECT count(*) FROM public.race_stage_profile_details d JOIN public.races r ON r.id=d.race_id WHERE r.name LIKE 'Annual QA Classic %')<>3 OR (SELECT count(*) FROM public.race_entry_rules e JOIN public.races r ON r.id=e.race_id WHERE r.name LIKE 'Annual QA Classic %')<>3 THEN RAISE EXCEPTION 'Calendar fixture incomplete'; END IF;
RAISE NOTICE 'PASS: three source races, stages, profiles and entry rules';
END $$;

INSERT INTO public.national_championship_config SELECT * FROM jsonb_populate_recordset(NULL::public.national_championship_config,'[{"id":true,"final_field_size":96,"direct_qualifier_count":0,"qualification_heat_max_size":110,"qualification_lead_days":21,"ranking_freeze_lead_days":35,"ranking_window_days":180,"recency_weight_days_0_30":"1.0000","recency_weight_days_31_60":"0.8500","recency_weight_days_61_90":"0.7000","recency_weight_days_91_120":"0.5500","recency_weight_days_121_180":"0.4000","updated_at":"2026-10-01 16:02:50.701026+00","organizer_supplies":{"energy_gels":6,"rain_jacket":"provided_if_needed","nutrition_packs":2,"bidons_water_bottles":8,"race_jersey_complete":1},"duty_window_days":3,"participation_decision_lead_days":7,"refusal_morale_penalty":2,"participation_morale_bonus":1,"climate_target_temp_c":"20.0","preferred_route_mountain_pct_max":"35","preferred_route_elevation_gain_max":3000,"preferred_route_elevation_per_km_max":"20"}]'::jsonb) ON CONFLICT DO NOTHING;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM public.national_championship_config WHERE id=true AND ranking_freeze_lead_days=35 AND final_field_size=96) THEN RAISE EXCEPTION 'Missing championship configuration'; END IF; RAISE NOTICE 'PASS: national championship configuration'; END $$;
INSERT INTO finance.accounts(system_code,currency,kind) VALUES('TREASURY','CASH','main') ON CONFLICT DO NOTHING;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM finance.accounts WHERE system_code='TREASURY' AND currency='CASH' AND kind='main') THEN RAISE EXCEPTION 'Missing treasury'; END IF; RAISE NOTICE 'PASS: treasury cash account present'; END $$;
CREATE TEMP TABLE qa_seed AS SELECT row_number() over() i,g.* FROM (VALUES ('worldteam',NULL,NULL,NULL,'DE',27),
('proteam','PRO_EAST',NULL,NULL,'JP',25),
('proteam','PRO_WEST',NULL,NULL,'FR',28),
('continental',NULL,'CONTINENTAL_AFRICA',NULL,'ZA',25),
('continental',NULL,'CONTINENTAL_AMERICA',NULL,'US',25),
('continental',NULL,'CONTINENTAL_ASIA',NULL,'JP',25),
('continental',NULL,'CONTINENTAL_EUROPE',NULL,'DE',25),
('continental',NULL,'CONTINENTAL_OCEANIA',NULL,'AU',25),
('continental',NULL,'ai_pool',NULL,'DE',66),
('amateur',NULL,NULL,'CENTRAL_EUROPE','DE',43),
('amateur',NULL,NULL,'CENTRAL_SOUTH_AFRICA','ZA',26),
('amateur',NULL,NULL,'EAST_SOUTHEAST_ASIA','JP',27),
('amateur',NULL,NULL,'INTERNATIONAL','DE',1),
('amateur',NULL,NULL,'NORTH_AMERICA','US',21),
('amateur',NULL,NULL,'NORTHERN_EASTERN_EUROPE','SE',29),
('amateur',NULL,NULL,'OCEANIA','AU',20),
('amateur',NULL,NULL,'SOUTH_AMERICA','BR',28),
('amateur',NULL,NULL,'SOUTH_ASIA','IN',16),
('amateur',NULL,NULL,'SOUTHERN_BALKAN_EUROPE','RS',48),
('amateur',NULL,NULL,'WEST_CENTRAL_ASIA','KZ',23),
('amateur',NULL,NULL,'WEST_NORTH_AFRICA','EG',17),
('amateur',NULL,NULL,'WESTERN_EUROPE','FR',47)) g(tier,t2,t3,ama,country_code,n) CROSS JOIN LATERAL generate_series(1,g.n);
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
SELECT 'Annual QA Team '||i,country_code,'#123456','#654321','annual-funding-qa/fixture.svg',tier::public.club_tier,t2,t3,ama,true,true,'main' FROM qa_seed;
ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;
INSERT INTO public.youth_academies(club_id,is_ai,is_active,activated_season,renewed_through_season)
SELECT id,true,true,1,1 FROM public.clubs WHERE name LIKE 'Annual QA Team %'
ON CONFLICT DO NOTHING;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.clubs WHERE name LIKE 'Annual QA Team %')<>617 OR (SELECT count(*) FROM public.youth_academies)<>617 THEN RAISE EXCEPTION 'Fixture count mismatch'; END IF;
 RAISE NOTICE 'PASS: 617 synthetic clubs and academies created';
END $$;
SELECT club_tier,count(*) FROM public.clubs GROUP BY 1;
SELECT public.ensure_youth_competition_memberships_v1(1);
SELECT competition_class,division_code,count(*) FROM public.youth_academy_competition_memberships GROUP BY 1,2;
SELECT jsonb_pretty(public.season_transition_extended_modules_preflight_v1(1,2));
DO $$ BEGIN
 IF (SELECT count(DISTINCT club_tier) FROM public.clubs)<>4 THEN RAISE EXCEPTION 'Missing senior tier'; END IF;
 IF NOT coalesce((public.season_transition_extended_modules_preflight_v1(1,2)->>'ok')::boolean,false) THEN RAISE EXCEPTION 'Extended preflight failed'; END IF;
END $$;
SELECT public.snapshot_team_rankings_for_season_v1(1);
SELECT public.sync_team_ranking_past_winners_from_snapshot_v1(1);
SELECT division,count(*),min(final_position),max(final_position) FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division;
DO $$ BEGIN
 IF (SELECT count(*) FROM public.team_ranking_season_snapshots WHERE season_number=1)<>617 THEN RAISE EXCEPTION 'Incomplete snapshot'; END IF;
 IF EXISTS(SELECT 1 FROM public.team_ranking_season_snapshots WHERE season_number=1 GROUP BY division HAVING count(*)<>count(DISTINCT final_position) OR min(final_position)<>1 OR max(final_position)<>count(*)) THEN RAISE EXCEPTION 'Invalid ranking positions'; END IF;
 IF (SELECT count(*) FROM public.team_ranking_past_winners WHERE season_number=1)<>(SELECT count(DISTINCT division) FROM public.team_ranking_season_snapshots WHERE season_number=1) THEN RAISE EXCEPTION 'Incomplete winners'; END IF;
 IF public.snapshot_team_rankings_for_season_v1(1)<>617 THEN RAISE EXCEPTION 'Snapshot retry failed'; END IF;
 RAISE NOTICE 'PASS: canonical ranking snapshot, division winners and repeated snapshot';
END $$;
INSERT INTO public.team_tier_balance_profiles SELECT * FROM jsonb_populate_recordset(NULL::public.team_tier_balance_profiles,'[{"metadata":{"label":"Developing/U23 starting balance","funding":"parent_club"},"tier_key":"developing_u23","club_type":"developing","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-27T12:15:59.253219+00:00","potential_max":90,"potential_min":55,"avg_overall_max":53,"avg_overall_min":49,"rare_cap_overall":60,"leader_salary_max":800,"leader_salary_min":300,"normal_salary_max":700,"normal_salary_min":150,"rider_max_overall":58,"rider_min_overall":46,"ai_finance_enabled":false,"avg_overall_target":51,"starting_cash_user":0,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":800000,"squad_market_value_min":300000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"Amateur starting balance"},"tier_key":"amateur","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":70,"potential_min":35,"avg_overall_max":55,"avg_overall_min":50,"rare_cap_overall":63,"leader_salary_max":1728,"leader_salary_min":800,"normal_salary_max":600,"normal_salary_min":200,"rider_max_overall":61,"rider_min_overall":46,"ai_finance_enabled":false,"avg_overall_target":52,"starting_cash_user":500000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":1000000,"squad_market_value_min":500000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"Continental starting balance"},"tier_key":"continental","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":75,"potential_min":40,"avg_overall_max":61,"avg_overall_min":57,"rare_cap_overall":69,"leader_salary_max":2000,"leader_salary_min":1300,"normal_salary_max":1300,"normal_salary_min":500,"rider_max_overall":67,"rider_min_overall":52,"ai_finance_enabled":false,"avg_overall_target":59,"starting_cash_user":1000000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":3000000,"squad_market_value_min":1000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"ProTeam starting balance"},"tier_key":"proteam","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":80,"potential_min":45,"avg_overall_max":68,"avg_overall_min":64,"rare_cap_overall":77,"leader_salary_max":4000,"leader_salary_min":2500,"normal_salary_max":3000,"normal_salary_min":1728,"rider_max_overall":75,"rider_min_overall":59,"ai_finance_enabled":false,"avg_overall_target":66,"starting_cash_user":1600000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":10000000,"squad_market_value_min":3000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"},{"metadata":{"label":"WorldTeam starting balance"},"tier_key":"worldteam","club_type":"main","created_at":"2026-06-22T12:46:24.052125+00:00","updated_at":"2026-08-31T14:29:31.601968+00:00","potential_max":85,"potential_min":50,"avg_overall_max":75,"avg_overall_min":72,"rare_cap_overall":84,"leader_salary_max":15000,"leader_salary_min":6000,"normal_salary_max":6000,"normal_salary_min":2500,"rider_max_overall":82,"rider_min_overall":66,"ai_finance_enabled":false,"avg_overall_target":73,"starting_cash_user":2500000,"target_roster_size":10,"default_hotel_level":"budget","default_flight_class":"economy","domestic_rider_count":10,"starting_staff_policy":"none","squad_market_value_max":30000000,"squad_market_value_min":10000000,"starting_assets_policy":"none","default_ground_transport":"standard_vans","existing_cash_floor_user":null,"default_staff_equipment_level":"basic","starting_race_supplies_policy":"none","starting_infrastructure_policy":"club_house_level_1_only","default_staff_accommodation_level":"shared"}]'::jsonb) ON CONFLICT DO NOTHING;
INSERT INTO public.first_names_master(country_code,first_name)
SELECT code, n FROM qa_countries CROSS JOIN unnest(ARRAY['Alex','Daniel','Martin','Lucas','Thomas','David']) n ON CONFLICT DO NOTHING;
INSERT INTO public.last_names_master(country_code,last_name)
SELECT code, 'Fixture'||code||i FROM qa_countries CROSS JOIN generate_series(1,30) i ON CONFLICT DO NOTHING;
DO $$ DECLARE fixture_club record; i integer; BEGIN
 FOR fixture_club IN SELECT id FROM public.clubs WHERE name LIKE 'Annual QA Team %' ORDER BY name LOOP
 FOR i IN 1..12 LOOP
 PERFORM public.generate_ai_roster_depth_rider_v1(fixture_club.id,(CASE i WHEN 1 THEN 'Leader' WHEN 2 THEN 'Sprinter' WHEN 3 THEN 'Climber' WHEN 4 THEN 'Breakaway' ELSE 'Domestique' END)::public.rider_role);
 END LOOP;
 END LOOP;
 IF (SELECT count(*) FROM public.club_riders)<>7404 THEN RAISE EXCEPTION 'Roster count mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM public.clubs c LEFT JOIN public.club_riders cr ON cr.club_id=c.id GROUP BY c.id HAVING count(cr.rider_id)<>12) THEN RAISE EXCEPTION 'Incomplete club roster'; END IF;
 IF EXISTS(SELECT 1 FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id WHERE r.contract_expires_at IS NULL OR r.contract_expires_at<=public.get_current_game_date_date()) THEN RAISE EXCEPTION 'Invalid rider contract'; END IF;
 RAISE NOTICE 'PASS: 7404 generated riders, 12 per club, valid contract expiration';
END $$;
SELECT c.club_tier,count(*) FROM public.club_riders cr JOIN public.clubs c ON c.id=cr.club_id GROUP BY 1;
DO $$ DECLARE fixture_club record; BEGIN
 FOR fixture_club IN SELECT id FROM public.clubs WHERE name LIKE 'Annual QA Team %' LOOP
  PERFORM public.initialize_club_rider_contracts(fixture_club.id);
  PERFORM public.initialize_club_rider_contracts(fixture_club.id);
 END LOOP;
 IF (SELECT count(*) FROM public.rider_contracts WHERE status='active')<>7404 THEN RAISE EXCEPTION 'Active contract count mismatch'; END IF;
 IF (SELECT count(*) FROM public.rider_payroll_state)<>7404 THEN RAISE EXCEPTION 'Payroll count mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM public.club_riders cr LEFT JOIN public.rider_contracts rc ON rc.rider_id=cr.rider_id AND rc.club_id=cr.club_id AND rc.status='active' WHERE rc.id IS NULL) THEN RAISE EXCEPTION 'Missing matching contract'; END IF;
 RAISE NOTICE 'PASS: 7404 active contracts and payroll records; repeated initialization safe';
END $$;
INSERT INTO public.season_transition_control_v1(id,timeline_id,is_armed) VALUES(true,gen_random_uuid(),false) ON CONFLICT(id) DO NOTHING;
SELECT public.admin_start_new_season_transition_timeline_v1(1,'Isolated annual funding QA');
SELECT * FROM public.season_transition_control_v1;
SELECT jsonb_pretty(public.season_transition_engine_preflight_v2(1,2,'lab'));
-- Advance only the isolated fixture clock to the source season end.
UPDATE public.game_state SET is_paused=true,month_number=12,day_number=31,hour_number=23,minute_number=59 WHERE id=true;
DO $$ BEGIN
 IF public.get_current_season_number()<>1 OR public.get_current_game_date_date() IS DISTINCT FROM public.get_game_date_for_season_end(1)::date THEN
 RAISE EXCEPTION 'Source season-end clock mismatch';
 END IF;
END $$;
SELECT public.season_transition_lab_register_checkpoint_v1('Annual funding isolated QA',1,'database_clone',NULL,'Rollback-only synthetic fixture');
SELECT id,status FROM public.season_transition_lab_checkpoints_v1;
DO $$ DECLARE cid uuid; report jsonb; BEGIN
 SELECT id INTO STRICT cid FROM public.season_transition_lab_checkpoints_v1 WHERE status='registered';
 report:=public.season_transition_lab_verify_checkpoint_v2(cid);
 RAISE NOTICE 'Checkpoint verification: %',report;
 IF NOT coalesce((report->>'ok')::boolean,false) THEN RAISE EXCEPTION 'Checkpoint verification failed'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.season_transition_lab_checkpoints_v1 WHERE id=cid AND status='ready') THEN RAISE EXCEPTION 'Checkpoint not ready'; END IF;
 RAISE NOTICE 'PASS: actual checkpoint verification and ready status';
END $$;
SELECT jsonb_pretty(public.season_transition_engine_preflight_v2(1,2,'lab'));
DO $$ DECLARE cid uuid; rid uuid; pre jsonb; BEGIN
pre:=public.season_transition_engine_preflight_v2(1,2,'lab');
IF NOT coalesce((pre->>'ok')::boolean,false) OR (pre->'persistence'->>'registered_tables')::int=0 OR (pre->'readiness'->>'required_components')::int=0 THEN RAISE EXCEPTION 'Configured preflight failed: %',pre; END IF;
SELECT id INTO STRICT cid FROM public.season_transition_lab_checkpoints_v1 WHERE status='ready';
rid:=public.season_transition_engine_create_run_v2(1,2,'lab',cid,0.42,'Annual funding integration QA');
RAISE NOTICE 'PASS: configured preflight and actual run creation: %',rid;
END $$;
DO $$ DECLARE rid uuid; report jsonb; actual_status text; BEGIN
SELECT id INTO STRICT rid FROM public.season_transition_engine_runs_v2 WHERE status='created';
report:=public.season_transition_engine_freeze_source_v2(rid);
RAISE NOTICE 'Source freeze report: %',report;
IF NOT coalesce((report->>'ok')::boolean,false) THEN RAISE EXCEPTION 'Source freeze failed: %',report; END IF;
UPDATE public.game_state SET season_number=2,month_number=1,day_number=1,hour_number=0,minute_number=0,is_paused=true WHERE id=true;
IF public.get_current_season_number()<>2 OR public.get_current_game_date_date() IS DISTINCT FROM DATE '2001-01-01' THEN RAISE EXCEPTION 'Target boundary mismatch'; END IF;
RAISE NOTICE 'PASS: isolated clock reached target season boundary';
report:=public.season_transition_engine_continue_v2(rid,false);
SELECT status INTO actual_status FROM public.season_transition_engine_runs_v2 WHERE id=rid;
RAISE NOTICE 'Transition report: %',report;
RAISE NOTICE 'Transition status: %',actual_status;
IF actual_status IS DISTINCT FROM 'completed' THEN RAISE EXCEPTION 'Full transition did not complete: %',report; END IF;
IF public.get_current_season_number()<>2 THEN RAISE EXCEPTION 'Target season not reached'; END IF;
IF (SELECT count(*) FROM public.races WHERE name LIKE 'Annual QA Classic %' AND extract(year from start_date)=2001)<>3 THEN RAISE EXCEPTION 'Target calendar count mismatch'; END IF;
RAISE NOTICE 'PASS: actual transition completed and target calendar cloned';
END $$;
-- Audit actual posted amounts against every eligible source snapshot.
DO $$
DECLARE bad integer; replay jsonb;
BEGIN
WITH eligible AS MATERIALIZED (
 SELECT s.club_id,s.club_tier,c.club_tier::text target_tier,s.final_position, (s.division='ai_pool' OR coalesce(s.tier3_division='ai_pool',false)) reserve_source, EXISTS(SELECT 1 FROM public.competition_transition_movements_v1 m WHERE m.club_id=s.club_id AND m.source_season=1 AND m.target_season=2 AND m.phase='sporting' AND m.movement_type IN ('direct_promotion','playoff_promotion') AND m.source_tier=s.club_tier AND m.target_tier=c.club_tier::text) sporting
 FROM public.team_ranking_season_snapshots s JOIN public.clubs c ON c.id=s.club_id
 WHERE s.season_number=1 AND c.deleted_at IS NULL AND c.is_active AND c.club_type='main' AND c.tier3_division IS DISTINCT FROM 'ai_pool'
), expected AS (
 SELECT s.club_id,x.kind,x.amount
 FROM eligible s
 CROSS JOIN LATERAL public.calculate_team_annual_funding_v1(2,CASE WHEN s.reserve_source OR NOT s.sporting THEN s.target_tier ELSE s.club_tier END,s.target_tier,s.final_position) a
 CROSS JOIN LATERAL (VALUES ('team_annual_funding',a.base_funding),('annual_position_bonus',CASE WHEN NOT s.reserve_source AND s.club_tier=s.target_tier THEN a.position_bonus ELSE 0 END),('annual_promotion_reward',CASE WHEN NOT s.reserve_source AND s.sporting THEN a.promotion_reward ELSE 0 END)) x(kind,amount)
 WHERE x.amount>0
), actual AS (
 SELECT (metadata->>'club_id')::uuid club_id,type::text kind,sum((metadata->>'amount')::bigint) amount,count(*) n
 FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1' AND metadata->>'target_season'='2' GROUP BY 1,2
)
SELECT count(*) INTO bad FROM expected e FULL JOIN actual a USING(club_id,kind)
WHERE e.amount IS DISTINCT FROM a.amount OR a.n IS DISTINCT FROM 1::bigint;
IF bad<>0 THEN RAISE EXCEPTION 'Per-team funding discrepancies: %',bad; END IF;
IF EXISTS(SELECT 1 FROM finance.transactions t LEFT JOIN finance.entries e ON e.transaction_id=t.id WHERE t.metadata->>'funding_policy_version'='annual_funding_v1' GROUP BY t.id HAVING count(e.transaction_id)<>2 OR sum(e.amount)<>0) THEN RAISE EXCEPTION 'Unbalanced annual transaction'; END IF;
replay:=private.apply_team_annual_funding_v1(1);
IF (replay->>'new_transactions')::int<>0 OR (replay->>'new_cash')::bigint<>0 THEN RAISE EXCEPTION 'Duplicate funding: %',replay; END IF;
IF NOT EXISTS(SELECT 1 FROM private.team_annual_funding_completion_v1 WHERE target_season=2) THEN RAISE EXCEPTION 'Missing completion marker'; END IF;
RAISE NOTICE 'PASS: every eligible team payment matches policy, balanced entries, unchanged-state replay zero';
END $$;
SELECT type,metadata->>'source_tier' source_tier,metadata->>'target_tier' target_tier,count(*),sum((metadata->>'amount')::bigint) amount FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1' GROUP BY 1,2,3 ORDER BY 1,2,3;
SELECT c.tier3_division,count(*),sum((t.metadata->>'amount')::bigint) amount FROM finance.transactions t JOIN public.clubs c ON c.id=(t.metadata->>'club_id')::uuid WHERE t.metadata->>'funding_policy_version'='annual_funding_v1' AND c.tier3_division='ai_pool' GROUP BY 1;

-- Read-only diagnostic within the synthetic transition transaction.
SELECT phase,movement_type,source_tier,target_tier,count(*) FROM public.competition_transition_movements_v1 WHERE source_season=1 AND target_season=2 GROUP BY 1,2,3,4 ORDER BY 1,2,3,4;
WITH paid AS (
 SELECT (metadata->>'club_id')::uuid club_id,metadata->>'source_tier' source_tier,metadata->>'target_tier' target_tier
 FROM finance.transactions WHERE type::text='annual_promotion_reward' AND metadata->>'target_season'='2'
)
SELECT p.source_tier,p.target_tier,count(*) paid,
 count(*) FILTER(WHERE EXISTS(SELECT 1 FROM public.competition_transition_movements_v1 m WHERE m.club_id=p.club_id AND m.source_season=1 AND m.target_season=2 AND m.phase='sporting' AND m.source_tier=p.source_tier AND m.target_tier=p.target_tier)) sporting_match
FROM paid p GROUP BY 1,2 ORDER BY 1,2;
SELECT s.division,c.tier3_division,c.club_tier,count(DISTINCT s.club_id) clubs,count(t.id) annual_transactions
FROM public.team_ranking_season_snapshots s JOIN public.clubs c ON c.id=s.club_id
LEFT JOIN finance.transactions t ON t.metadata->>'club_id'=s.club_id::text AND t.metadata->>'funding_policy_version'='annual_funding_v1'
WHERE s.season_number=1 AND (s.division='ai_pool' OR c.tier3_division='ai_pool') GROUP BY 1,2,3 ORDER BY 1,2,3;
ROLLBACK;
