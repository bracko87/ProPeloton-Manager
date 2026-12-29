-- #360. Install atomically before rollover. No payouts run during installation.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $check$
BEGIN
 IF EXISTS (
   SELECT FROM (VALUES
    ('run_competition_rewards_v2','6d08b1860aedec0acb11f7186e0db102'),
    ('run_finances_rewards_season_transition_v1','caab1e6bb3c157841de90b959dcd84d5'),
    ('season_transition_engine_apply_rewards_trusted_v2','44ebac579270a1f0b6ec6c5002cca5dc'),
    ('sponsor_finalize_main_offer_portfolio_v5','015a613c17a3bac80cae65bad3141aab'),
    ('sponsor_secondary_offer_balance_guard_v2','ac09a16276ec86037d742f045e58298f')
   ) AS expected(name, body_hash)
   WHERE NOT EXISTS (SELECT FROM pg_proc p WHERE p.pronamespace='public'::regnamespace
      AND p.proname=expected.name AND md5(replace(p.prosrc,chr(13),''))=expected.body_hash)
 ) THEN RAISE EXCEPTION 'Annual funding baseline changed. Reconcile before installation.'; END IF;
END $check$;

-- Annual funding schedule in whole USD.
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
-- Atomic season-wide completion marker; no recalculation after successful payment.
CREATE TABLE private.team_annual_funding_completion_v1 (
 target_season integer PRIMARY KEY CHECK(target_season>=2),
 source_season integer NOT NULL CHECK(source_season=target_season-1),
 timeline_id uuid NOT NULL,
 paid_cash bigint NOT NULL CHECK(paid_cash>=0),
 paid_transactions integer NOT NULL CHECK(paid_transactions>=0),
 completed_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON private.team_annual_funding_completion_v1 FROM PUBLIC,anon,authenticated;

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
 IF EXISTS (SELECT 1 FROM private.team_annual_funding_completion_v1 m WHERE m.target_season=target AND m.timeline_id<>timeline) THEN
   RAISE EXCEPTION 'Annual funding already recorded on a different timeline';
 END IF;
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
 IF count_paid=0 THEN RAISE EXCEPTION 'No eligible funding recipients'; END IF;
 INSERT INTO private.team_annual_funding_completion_v1(target_season,source_season,timeline_id,paid_cash,paid_transactions)
 VALUES(target,p_source_season,timeline,paid,count_paid);
 RETURN jsonb_build_object('ok',true,'target_season',target,'new_transactions',count_paid,'new_cash',paid);
END;
$$;
REVOKE ALL ON FUNCTION private.apply_team_annual_funding_v1(integer) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION public.run_competition_rewards_v2(p_source_season integer, p_dry_run boolean DEFAULT true)
 RETURNS TABLE(reward_grant_id uuid, club_id uuid, club_name text, division text, snapshot_tier text, final_position integer, cash_total bigint, coin_total integer, reward_details jsonb, finance_transaction_id uuid, owner_user_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_timeline uuid;
begin
  if auth.role() is distinct from 'service_role' then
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
CREATE OR REPLACE FUNCTION public.run_finances_rewards_season_transition_v1(p_transition_run_id uuid, p_source_season integer, p_target_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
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
        and (o.metadata->>'full_season_contract_total_value') =
            (coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))::text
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
        and (o.metadata->>'full_season_contract_total_value') =
            (coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))::text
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

  select coalesce(max(case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        and (o.metadata->>'full_season_contract_total_value') =
            (coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))::text
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end),0)::bigint
  into v_standard_reference_total
  from public.club_sponsor_offers o
  where o.club_id=p_club_id and o.season_number=p_season
    and o.sponsor_kind='main' and o.status='offered'
    and coalesce(o.main_sponsor_deal_type,'standard')='standard';

  if v_standard_reference_total<=0 then
    select coalesce(max(case when coalesce(o.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        and (o.metadata->>'full_season_contract_total_value') =
            (coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0))::text
        then (o.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(o.full_season_guaranteed_amount,o.guaranteed_amount,0)+coalesce(o.full_season_bonus_pool_amount,o.bonus_pool_amount,0)) end),0)::bigint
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
    -- A refresh date alone does not supply a new offer price.
    v_base_total:=case when coalesce(v_offer.metadata->>'economic_model_v5_base_contract_total','') ~ '^[0-9]+$'
        and (v_offer.metadata->>'full_season_contract_total_value') =
            (coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)+coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0))::text
        then (v_offer.metadata->>'economic_model_v5_base_contract_total')::bigint
        else greatest(0,coalesce(v_offer.full_season_guaranteed_amount,v_offer.guaranteed_amount,0)+coalesce(v_offer.full_season_bonus_pool_amount,v_offer.bonus_pool_amount,0)) end;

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
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(old.metadata->>'technical_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(old.metadata->>'technical_annual_growth_base_amount')::bigint;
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
  elsif new.full_season_guaranteed_amount is distinct from old.full_season_guaranteed_amount then
    v_raw_base:=greatest(0,coalesce(new.full_season_guaranteed_amount,new.guaranteed_amount,0));
  elsif coalesce(old.metadata->>'secondary_annual_growth_base_amount','') ~ '^[0-9]+$' then
    v_raw_base:=(old.metadata->>'secondary_annual_growth_base_amount')::bigint;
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

CREATE TRIGGER trg_sponsor_technical_annual_growth_guard_v1
BEFORE INSERT OR UPDATE OF sponsor_kind,status,full_season_guaranteed_amount,
  proration_factor,coverage_months,guaranteed_amount,monthly_amount,
  bonus_pool_amount,full_season_bonus_pool_amount,last_refreshed_game_month,
  last_refreshed_game_day
ON public.club_sponsor_offers
FOR EACH ROW EXECUTE FUNCTION public.sponsor_technical_offer_annual_growth_guard_v1();

REVOKE ALL ON FUNCTION public.run_competition_rewards_v2(integer,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.run_competition_rewards_v2(integer,boolean) TO service_role;
REVOKE ALL ON FUNCTION public.run_finances_rewards_season_transition_v1(uuid,integer,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.run_finances_rewards_season_transition_v1(uuid,integer,integer) TO service_role;
REVOKE ALL ON FUNCTION public.season_transition_engine_apply_rewards_trusted_v2(integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.season_transition_engine_apply_rewards_trusted_v2(integer) TO service_role;
REVOKE ALL ON FUNCTION public.sponsor_technical_offer_annual_growth_guard_v1() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON private.team_annual_funding_completion_v1 FROM service_role;
REVOKE ALL ON FUNCTION private.apply_team_annual_funding_v1(integer) FROM service_role;
COMMIT;
