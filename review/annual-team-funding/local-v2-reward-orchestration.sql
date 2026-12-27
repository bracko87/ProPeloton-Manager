\set ON_ERROR_STOP on
BEGIN;
DO $$
BEGIN
 IF current_database() <> 'ppm_v29_full_integration_test'
    OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
    OR inet_server_port() IS DISTINCT FROM 55432 THEN
   RAISE EXCEPTION 'Wrong database: expected local ppm_v29_full_integration_test on 127.0.0.1:55432';
 END IF;
 IF public.get_current_season_number() <> 1 THEN
   RAISE EXCEPTION 'Fixture test expects isolated database at Season 1';
 END IF;
END $$;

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

-- Review only. Uses the verified finance ledger schema. Not a production migration.
CREATE OR REPLACE FUNCTION private.apply_team_annual_funding_v1(p_source_season integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog AS $$
DECLARE
 target integer := p_source_season+1;
 r record; a record; item record;
 treasury uuid; account uuid; tx uuid; ref uuid;
 paid bigint:=0; count_paid integer:=0;
 timeline uuid;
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
 SELECT id INTO STRICT treasury FROM finance.accounts
 WHERE system_code='TREASURY' AND currency='CASH' AND kind='main';
 FOR r IN
   SELECT s.club_id,s.club_tier source_tier,c.club_tier::text target_tier,s.final_position
   FROM public.team_ranking_season_snapshots s
   JOIN public.clubs c ON c.id=s.club_id
   WHERE s.season_number=p_source_season AND c.deleted_at IS NULL
     AND c.is_active AND c.club_type='main'
   ORDER BY s.club_id
 LOOP
   SELECT * INTO STRICT a FROM public.calculate_team_annual_funding_v1(target,r.source_tier,r.target_tier,r.final_position);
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
 RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',count_paid,'new_cash',paid);
END;
$$;
REVOKE ALL ON FUNCTION private.apply_team_annual_funding_v1(integer) FROM PUBLIC,anon,authenticated;


-- The isolated integration DB has no country seed data; add one fixture country.
-- The enclosing transaction rolls this row back with the test clubs.
INSERT INTO public.countries(code,name,is_selectable)
VALUES('QX','Annual Funding QA Fixture',false);

-- This is a finance-only fixture: skip automatic starter equipment seeding,
-- which depends on a populated equipment catalog not present in this test DB.
-- Keep all other club triggers (including finance account creation) enabled.
ALTER TABLE public.clubs DISABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs DISABLE TRIGGER trg_new_club_creation_setup_v1;

CREATE TEMP TABLE annual_funding_fixture (
 club_id uuid PRIMARY KEY,
 source_tier text NOT NULL,
 target_tier text NOT NULL,
 final_position integer NOT NULL,
 division text NOT NULL,
 expected_credit bigint NOT NULL,
 initial_cash numeric NOT NULL
) ON COMMIT DROP;

WITH seed(name,source_tier,target_tier,final_position,expected_credit,division) AS (
 VALUES
 ('Annual Funding QA World Same','worldteam','worldteam',1,2000000::bigint,'annual-funding-qa-world-same'),
 ('Annual Funding QA Promoted','proteam','worldteam',1,1800000::bigint,'annual-funding-qa-promoted'),
 ('Annual Funding QA Relegated','worldteam','proteam',1,1000000::bigint,'annual-funding-qa-relegated'),
 ('Annual Funding QA Continental','continental','continental',1,900000::bigint,'annual-funding-qa-continental'),
 ('Annual Funding QA Amateur','amateur','amateur',1,500000::bigint,'annual-funding-qa-amateur')
), inserted AS (
 INSERT INTO public.clubs(name,country_code,primary_color,secondary_color,logo_path,club_tier,tier2_division,tier3_division,amateur_division,is_ai,is_active,club_type)
 SELECT name,'QX','#123456','#654321','annual-funding-qa/fixture.svg',target_tier::public.club_tier,
   CASE WHEN target_tier='proteam' THEN 'PRO_EAST' END,
   CASE WHEN target_tier='continental' THEN 'CONTINENTAL_EUROPE' END,
   CASE WHEN target_tier='amateur' THEN 'CENTRAL_EUROPE' END,
   true,true,'main'
 FROM seed
 RETURNING id,name
)
INSERT INTO annual_funding_fixture(club_id,source_tier,target_tier,final_position,division,expected_credit,initial_cash)
SELECT i.id,s.source_tier,s.target_tier,s.final_position,s.division,s.expected_credit,0::numeric
FROM inserted i JOIN seed s ON s.name=i.name;

ALTER TABLE public.clubs ENABLE TRIGGER trg_clubs_after_insert_seed_starter_equipment_v1;
ALTER TABLE public.clubs ENABLE TRIGGER trg_new_club_creation_setup_v1;

UPDATE annual_funding_fixture f SET initial_cash=c.cash_balance
FROM public.clubs c WHERE c.id=f.club_id;

INSERT INTO public.team_ranking_season_snapshots(
 season_number,division,club_id,club_name,country_code,club_tier,points,final_position,is_ai,is_active
)
SELECT 1,f.division,f.club_id,c.name,'QX',f.source_tier,1000,f.final_position,true,true
FROM annual_funding_fixture f JOIN public.clubs c ON c.id=f.club_id;

-- Isolate this fake completed transition from any existing test history.
UPDATE public.game_state SET season_number=2 WHERE id=true;
INSERT INTO public.season_transition_control_v1(
 id,timeline_id,is_armed,armed_source_season,armed_target_season,armed_at,armed_note
)
VALUES(true,gen_random_uuid(),false,NULL,NULL,NULL,'rollback-only annual funding fixture')
ON CONFLICT(id) DO UPDATE SET
 timeline_id=excluded.timeline_id,is_armed=false,armed_source_season=NULL,
 armed_target_season=NULL,armed_at=NULL,armed_note=excluded.armed_note;

INSERT INTO public.season_transition_runs_v1(timeline_id,source_season,target_season,status,finished_at)
SELECT timeline_id,1,2,'completed',now()
FROM public.season_transition_control_v1 WHERE id=true;

-- The isolated fixture may not contain the treasury account, so seed it transactionally.
INSERT INTO finance.accounts(system_code,currency,kind)
VALUES('TREASURY','CASH','main') ON CONFLICT DO NOTHING;

CREATE TEMP TABLE annual_funding_treasury_before(balance bigint) ON COMMIT DROP;
INSERT INTO annual_funding_treasury_before
SELECT COALESCE(ab.balance,0)
FROM finance.accounts a LEFT JOIN finance.account_balances ab ON ab.account_id=a.id
WHERE a.system_code='TREASURY' AND a.currency='CASH' AND a.kind='main';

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

SET LOCAL request.jwt.claim.role='service_role';
SET LOCAL request.jwt.claims='{"role":"service_role"}';
-- Exercise the real V2 reward orchestrator, with a completed legacy fixture.
CREATE TEMP TABLE qa_v2_run(id uuid PRIMARY KEY);
WITH ins AS (
 INSERT INTO public.season_transition_engine_runs_v2(source_season,target_season,mode,status,source_end_date,target_start_date,metadata)
 SELECT 1,2,'lab','core_validated',date '2000-12-31',date '2001-01-01',jsonb_build_object('legacy_transition_run_id',r.id)
 FROM public.season_transition_runs_v1 r JOIN public.season_transition_control_v1 c ON c.timeline_id=r.timeline_id
 WHERE c.id=true AND r.source_season=1 AND r.target_season=2 AND r.status='completed'
 RETURNING id
) INSERT INTO qa_v2_run SELECT id FROM ins;

-- Inject a failure at the annual payment stage, after ordinary rewards have run.
CREATE FUNCTION pg_temp.qa_fail_annual_payment() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF NEW.type='team_annual_funding' THEN RAISE EXCEPTION 'QA injected annual payment failure'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER qa_fail_annual_payment BEFORE INSERT ON finance.transactions
FOR EACH ROW EXECUTE FUNCTION pg_temp.qa_fail_annual_payment();

DO $qa$
DECLARE r jsonb; run_id_value uuid;
BEGIN
 SELECT id INTO STRICT run_id_value FROM qa_v2_run;
 r:=public.season_transition_engine_apply_rewards_v2(run_id_value);
 IF r->>'retryable' IS DISTINCT FROM 'true' OR r->>'error' NOT LIKE '%QA injected annual payment failure%' THEN RAISE EXCEPTION 'Unexpected failure result: %',r; END IF;
 IF EXISTS(SELECT 1 FROM public.season_reward_guard WHERE source_season=1) OR EXISTS(SELECT 1 FROM public.club_season_reward_grants WHERE source_season=1) OR EXISTS(SELECT 1 FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1') THEN RAISE EXCEPTION 'Failed phase left payment records'; END IF;
 IF EXISTS(SELECT 1 FROM annual_funding_fixture x JOIN public.clubs c ON c.id=x.club_id WHERE c.cash_balance<>x.initial_cash) THEN RAISE EXCEPTION 'Failed phase changed cash'; END IF;
 IF (SELECT status FROM public.season_transition_engine_runs_v2 WHERE id=run_id_value) IS DISTINCT FROM 'core_validated' THEN RAISE EXCEPTION 'Wrong recovery status'; END IF;
 RAISE NOTICE 'PASS: real V2 reward phase failed safely and rolled back ordinary and annual payments';
END $qa$;
DROP TRIGGER qa_fail_annual_payment ON finance.transactions;
DO $qa$
DECLARE r jsonb; run_id_value uuid; n integer;
BEGIN
 SELECT id INTO STRICT run_id_value FROM qa_v2_run;
 r:=public.season_transition_engine_apply_rewards_v2(run_id_value);
 IF r->>'status' IS DISTINCT FROM 'rewards_applied' OR (r#>>'{report,annual_funding,new_cash}')::bigint IS DISTINCT FROM 6200000::bigint THEN RAISE EXCEPTION 'Unexpected retry: %',r; END IF;
 SET CONSTRAINTS ALL IMMEDIATE;
 SELECT count(*) INTO n FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 IF n<>9 THEN RAISE EXCEPTION 'Expected nine annual transactions, got %',n; END IF;
 r:=public.season_transition_engine_apply_rewards_v2(run_id_value);
 IF r->>'already_applied' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Unexpected repeated run: %',r; END IF;
 SELECT count(*) INTO n FROM finance.transactions WHERE metadata->>'funding_policy_version'='annual_funding_v1';
 IF n<>9 THEN RAISE EXCEPTION 'Duplicate transactions'; END IF;
 RAISE NOTICE 'PASS: real V2 reward phase retry, annual funding and repeated orchestration';
END $qa$;
ROLLBACK;
