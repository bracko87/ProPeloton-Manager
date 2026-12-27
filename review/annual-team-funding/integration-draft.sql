-- REVIEW ONLY: not a migration. Apply after policy and ledger in isolated database.
-- Main sponsor uplift candidate; secondary and technical paths still pending.
CREATE OR REPLACE FUNCTION public.sponsor_finalize_main_offer_portfolio_v6(p_club_id uuid, p_season integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_base jsonb;
  v_offer record;
  v_v5_total bigint;
  v_full_total bigint;
  v_full_guaranteed bigint;
  v_full_bonus bigint;
  v_current_total bigint;
  v_current_guaranteed bigint;
  v_current_bonus bigint;
  v_monthly bigint;
  v_share numeric;
  v_factor numeric;
  v_preview jsonb;
  v_preview_total bigint;
  v_previewed integer:=0;
begin
  v_base:=public.sponsor_finalize_main_offer_portfolio_v5(p_club_id,p_season);

  for v_offer in
    select o.*
    from public.club_sponsor_offers o
    where o.club_id=p_club_id
      and o.season_number=p_season
      and o.sponsor_kind='main'
      and o.status='offered'
    order by o.created_at,o.id
  loop
    v_v5_total:=greatest(0,coalesce(
      nullif(v_offer.metadata->>'full_season_contract_total_value','')::bigint,
      coalesce(v_offer.full_season_guaranteed_amount,0)+coalesce(v_offer.full_season_bonus_pool_amount,0)
    ));
    v_full_total:=round(v_v5_total::numeric*0.70*power(1.05::numeric,greatest(0,p_season-1)))::bigint;
    v_share:=coalesce(nullif(v_offer.metadata->>'guaranteed_share_pct','')::numeric,
      case when coalesce(v_offer.main_sponsor_deal_type,'standard')='naming_rights' then 80 else 70 end);
    v_share:=greatest(0,least(100,v_share));
    v_full_guaranteed:=floor(v_full_total::numeric*v_share/100.0)::bigint;
    v_full_bonus:=greatest(0,v_full_total-v_full_guaranteed);
    v_factor:=greatest(0.01,least(1.0,coalesce(v_offer.proration_factor,
      case when coalesce(v_offer.coverage_months,0)>0 then v_offer.coverage_months::numeric/12.0 else 1.0 end)));
    v_current_total:=round(v_full_total::numeric*v_factor)::bigint;
    v_current_guaranteed:=floor(v_full_guaranteed::numeric*v_factor)::bigint;
    v_current_bonus:=greatest(0,v_current_total-v_current_guaranteed);
    v_monthly:=case when coalesce(v_offer.coverage_months,0)>0
      then floor(v_current_guaranteed::numeric/v_offer.coverage_months)::bigint else v_current_guaranteed end;

    update public.club_sponsor_offers o
    set full_season_guaranteed_amount=v_full_guaranteed,
        full_season_bonus_pool_amount=v_full_bonus,
        guaranteed_amount=v_current_guaranteed,
        bonus_pool_amount=v_current_bonus,
        monthly_amount=v_monthly,
        metadata=(case
          when coalesce(o.metadata->>'offer_description_version','')='v5_total_breakdown'
            then coalesce(o.metadata,'{}'::jsonb)-'description'-'offer_description_version'
          else coalesce(o.metadata,'{}'::jsonb)
        end) || jsonb_build_object(
          'economic_model_version','v6_reduced_30_market_split',
          'pre_reduction_full_season_contract_total_value',v_v5_total,
          'sponsor_total_reduction_pct',30,
          'full_season_contract_total_value',v_full_total,
          'contract_total_value',v_current_total,
          'guaranteed_amount',v_current_guaranteed,
          'bonus_pool_amount',v_current_bonus,
          'guaranteed_share_pct',round(v_share,2),
          'bonus_share_pct',round(100-v_share,2),
          'objective_market_policy','country_market_groups_v4',
          'economics_refreshed_at',now()
        )
    where o.id=v_offer.id;
  end loop;

  for v_offer in
    select o.id
    from public.club_sponsor_offers o
    where o.club_id=p_club_id
      and o.season_number=p_season
      and o.sponsor_kind='main'
      and o.status='offered'
  loop
    v_preview:=public.sponsor_build_offer_preview_objectives_v4(v_offer.id);
    select coalesce(sum((x.value->>'estimated_reward_amount')::bigint),0)::bigint
      into v_preview_total
    from jsonb_array_elements(coalesce(v_preview,'[]'::jsonb)) as x(value);

    update public.club_sponsor_offers o
    set metadata=coalesce(o.metadata,'{}'::jsonb)||jsonb_build_object(
      'preview_objectives',coalesce(v_preview,'[]'::jsonb),
      'preview_objectives_version','v4_market_group_split',
      'preview_objective_count',jsonb_array_length(coalesce(v_preview,'[]'::jsonb)),
      'preview_objective_total_reward',v_preview_total,
      'preview_objectives_match_bonus_pool',v_preview_total=coalesce(o.bonus_pool_amount,0),
      'preview_objectives_refreshed_at',now()
    )
    where o.id=v_offer.id;
    v_previewed:=v_previewed+1;
  end loop;

  return coalesce(v_base,'{}'::jsonb)||jsonb_build_object(
    'economic_model_version','v6_reduced_30_market_split',
    'total_reduction_pct',30,
    'objective_market_policy','country_market_groups_v4',
    'offers_previewed',v_previewed
  );
end;
$function$

;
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
      case
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='proteam' and sp.target_tier='worldteam' then 100000
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='continental' and sp.target_tier='proteam' then 50000
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='amateur' and sp.target_tier='continental' then 25000
        else 0 end::bigint as promo_cash,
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
      case
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='proteam' and sp.target_tier='worldteam' then 'PRO_PLAYOFF_PROMOTION'
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='continental' and sp.target_tier='proteam' then 'CONTINENTAL_PLAYOFF_PROMOTION'
        when p_source_season<1 and sp.movement_type='playoff_promotion' and s.club_tier='amateur' and sp.target_tier='continental' then 'AMATEUR_PLAYOFF_PROMOTION'
        else null end::text as promo_code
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
$function$

;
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
$function$

;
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
    v_result := v_result || jsonb_build_object('annual_funding',private.apply_team_annual_funding_v1(p_source_season));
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
$function$

;
