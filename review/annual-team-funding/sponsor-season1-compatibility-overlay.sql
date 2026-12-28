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

