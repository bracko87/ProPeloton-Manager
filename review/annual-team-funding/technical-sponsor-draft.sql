-- Review only; technical monetary offers, not discounts.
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
        v_full_guaranteed := round((floor(random() * (30000 - 12000 + 1) + 12000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint;
        v_discount := round((5 + random() * 3)::numeric, 2);
      when 'proteam' then
        v_full_guaranteed := round((floor(random() * (75000 - 30000 + 1) + 30000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint;
        v_discount := round((8 + random() * 4)::numeric, 2);
      when 'worldteam' then
        v_full_guaranteed := round((floor(random() * (180000 - 75000 + 1) + 75000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint;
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
$function$

;
CREATE OR REPLACE FUNCTION public.sponsor_refresh_daily_offers_core_v1(p_club_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_owner_user_id uuid;
  v_club_tier public.club_tier;
  v_season integer;
  v_game_month integer;
  v_game_day integer;
  v_coverage_months integer;
  v_proration_factor numeric(8,4);
  v_abs_day integer;
  v_repriced_count integer := 0;
  v_rerolled_main integer := 0;
  v_rerolled_secondary integer := 0;
  v_rerolled_technical integer := 0;
begin
  if p_club_id is null then
    raise exception 'p_club_id is required';
  end if;

  select
    c.owner_user_id,
    c.club_tier
  into
    v_owner_user_id,
    v_club_tier
  from public.clubs c
  where c.id = p_club_id
    and c.deleted_at is null
  limit 1;

  if v_owner_user_id is null then
    raise exception 'Club not found or deleted';
  end if;

  if auth.uid() is not null
     and auth.role() <> 'service_role'
     and not (
       v_owner_user_id = auth.uid()
       or exists (
         select 1
         from public.club_memberships cm
         where cm.club_id = p_club_id
           and cm.user_id = auth.uid()
       )
     ) then
    raise exception 'You are not allowed to refresh sponsor offers for this club';
  end if;

  select
    coalesce(gs.season_number, 1),
    coalesce(gs.month_number, 1),
    coalesce(gs.day_number, 1)
  into
    v_season,
    v_game_month,
    v_game_day
  from public.game_state gs
  limit 1;

  v_coverage_months := greatest(1, 13 - v_game_month);
  v_proration_factor := round((v_coverage_months::numeric / 12.0), 4);
  v_abs_day := ((v_game_month - 1) * 31) + v_game_day;

  -- First classify offered rows for current season.
  perform public.sponsor_mark_offer_rotation(p_club_id, v_season);

  -- Reprice ALL offered rows to current season coverage.
  update public.club_sponsor_offers o
  set
    generated_game_month = v_game_month,
    coverage_months = v_coverage_months,
    proration_factor = v_proration_factor,
    guaranteed_amount = round(o.full_season_guaranteed_amount::numeric * v_proration_factor, 0)::bigint,
    bonus_pool_amount = round(o.full_season_bonus_pool_amount::numeric * v_proration_factor, 0)::bigint,
    monthly_amount = case
      when v_coverage_months > 0
        then round((round(o.full_season_guaranteed_amount::numeric * v_proration_factor, 0)::bigint)::numeric / v_coverage_months, 0)::bigint
      else round(o.full_season_guaranteed_amount::numeric * v_proration_factor, 0)::bigint
    end
  where o.club_id = p_club_id
    and o.season_number = v_season
    and o.status = 'offered';

  get diagnostics v_repriced_count = row_count;

  -- Reroll rotating MAIN offers every 1 day.
  with due as (
    select
      o.id,
      case v_club_tier
        when 'continental' then floor(random() * (60000 - 25000 + 1) + 25000)::bigint
        when 'proteam' then floor(random() * (180000 - 90000 + 1) + 90000)::bigint
        when 'worldteam' then floor(random() * (600000 - 250000 + 1) + 250000)::bigint
        else 0::bigint
      end as full_g,
      case v_club_tier
        when 'continental' then floor(random() * (40000 - 15000 + 1) + 15000)::bigint
        when 'proteam' then floor(random() * (120000 - 60000 + 1) + 60000)::bigint
        when 'worldteam' then floor(random() * (450000 - 150000 + 1) + 150000)::bigint
        else 0::bigint
      end as full_b
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
      and o.sponsor_kind = 'main'
      and o.refresh_mode = 'rotating'
      and (
        o.last_refreshed_game_month is null
        or o.last_refreshed_game_day is null
        or (
          v_abs_day - (((o.last_refreshed_game_month - 1) * 31) + o.last_refreshed_game_day)
        ) >= greatest(o.rotation_interval_days, 1)
      )
  )
  update public.club_sponsor_offers o
  set
    generated_game_month = v_game_month,
    coverage_months = v_coverage_months,
    proration_factor = v_proration_factor,
    full_season_guaranteed_amount = d.full_g,
    full_season_bonus_pool_amount = d.full_b,
    guaranteed_amount = round(d.full_g::numeric * v_proration_factor, 0)::bigint,
    bonus_pool_amount = round(d.full_b::numeric * v_proration_factor, 0)::bigint,
    monthly_amount = case
      when v_coverage_months > 0
        then round((round(d.full_g::numeric * v_proration_factor, 0)::bigint)::numeric / v_coverage_months, 0)::bigint
      else round(d.full_g::numeric * v_proration_factor, 0)::bigint
    end,
    last_refreshed_game_month = v_game_month,
    last_refreshed_game_day = v_game_day,
    metadata = coalesce(o.metadata, '{}'::jsonb)
      || jsonb_build_object(
        'last_rotated_game_month', v_game_month,
        'last_rotated_game_day', v_game_day,
        'preview_objective_count',
          case
            when v_coverage_months >= 9 then 3
            when v_coverage_months >= 5 then 2
            else 1
          end
      )
  from due d
  where o.id = d.id;

  get diagnostics v_rerolled_main = row_count;

  -- Reroll rotating SECONDARY offers every 1 day.
  with due as (
    select
      o.id,
      case v_club_tier
        when 'amateur' then floor(random() * (12000 - 5000 + 1) + 5000)::bigint
        when 'continental' then floor(random() * (20000 - 8000 + 1) + 8000)::bigint
        when 'proteam' then floor(random() * (45000 - 20000 + 1) + 20000)::bigint
        when 'worldteam' then floor(random() * (120000 - 50000 + 1) + 50000)::bigint
        else 0::bigint
      end as full_g
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
      and o.sponsor_kind = 'secondary'
      and o.refresh_mode = 'rotating'
      and (
        o.last_refreshed_game_month is null
        or o.last_refreshed_game_day is null
        or (
          v_abs_day - (((o.last_refreshed_game_month - 1) * 31) + o.last_refreshed_game_day)
        ) >= greatest(o.rotation_interval_days, 1)
      )
  )
  update public.club_sponsor_offers o
  set
    generated_game_month = v_game_month,
    coverage_months = v_coverage_months,
    proration_factor = v_proration_factor,
    full_season_guaranteed_amount = d.full_g,
    full_season_bonus_pool_amount = 0,
    guaranteed_amount = round(d.full_g::numeric * v_proration_factor, 0)::bigint,
    bonus_pool_amount = 0,
    monthly_amount = case
      when v_coverage_months > 0
        then round((round(d.full_g::numeric * v_proration_factor, 0)::bigint)::numeric / v_coverage_months, 0)::bigint
      else round(d.full_g::numeric * v_proration_factor, 0)::bigint
    end,
    last_refreshed_game_month = v_game_month,
    last_refreshed_game_day = v_game_day,
    metadata = coalesce(o.metadata, '{}'::jsonb)
      || jsonb_build_object(
        'last_rotated_game_month', v_game_month,
        'last_rotated_game_day', v_game_day
      )
  from due d
  where o.id = d.id;

  get diagnostics v_rerolled_secondary = row_count;

  -- Reroll rotating TECHNICAL offers every 3 days.
  with due as (
    select
      o.id,
      case v_club_tier
        when 'continental' then round((floor(random() * (10000 - 4000 + 1) + 4000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint
        when 'proteam' then round((floor(random() * (25000 - 10000 + 1) + 10000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint
        when 'worldteam' then round((floor(random() * (60000 - 25000 + 1) + 25000)::bigint)::numeric*power(1.05::numeric,greatest(0,v_season-1)))::bigint
        else 0::bigint
      end as full_g,
      case v_club_tier
        when 'continental' then round((5 + random() * 3)::numeric, 2)
        when 'proteam' then round((8 + random() * 4)::numeric, 2)
        when 'worldteam' then round((10 + random() * 5)::numeric, 2)
        else null::numeric
      end as new_discount
    from public.club_sponsor_offers o
    where o.club_id = p_club_id
      and o.season_number = v_season
      and o.status = 'offered'
      and o.sponsor_kind = 'technical'
      and o.refresh_mode = 'rotating'
      and (
        o.last_refreshed_game_month is null
        or o.last_refreshed_game_day is null
        or (
          v_abs_day - (((o.last_refreshed_game_month - 1) * 31) + o.last_refreshed_game_day)
        ) >= greatest(o.rotation_interval_days, 1)
      )
  )
  update public.club_sponsor_offers o
  set
    generated_game_month = v_game_month,
    coverage_months = v_coverage_months,
    proration_factor = v_proration_factor,
    full_season_guaranteed_amount = d.full_g,
    full_season_bonus_pool_amount = 0,
    guaranteed_amount = round(d.full_g::numeric * v_proration_factor, 0)::bigint,
    bonus_pool_amount = 0,
    monthly_amount = case
      when v_coverage_months > 0
        then round((round(d.full_g::numeric * v_proration_factor, 0)::bigint)::numeric / v_coverage_months, 0)::bigint
      else round(d.full_g::numeric * v_proration_factor, 0)::bigint
    end,
    technical_discount_pct = d.new_discount,
    last_refreshed_game_month = v_game_month,
    last_refreshed_game_day = v_game_day,
    metadata = coalesce(o.metadata, '{}'::jsonb)
      || jsonb_build_object(
        'last_rotated_game_month', v_game_month,
        'last_rotated_game_day', v_game_day
      )
  from due d
  where o.id = d.id;

  get diagnostics v_rerolled_technical = row_count;

  -- Reclassify again after rerolls so "best 2 / best 3 / best 1" stays correct.
  perform public.sponsor_mark_offer_rotation(p_club_id, v_season);

  return jsonb_build_object(
    'club_id', p_club_id,
    'season_number', v_season,
    'game_month', v_game_month,
    'game_day', v_game_day,
    'repriced_count', v_repriced_count,
    'rerolled_main', v_rerolled_main,
    'rerolled_secondary', v_rerolled_secondary,
    'rerolled_technical', v_rerolled_technical
  );
end;
$function$

;
