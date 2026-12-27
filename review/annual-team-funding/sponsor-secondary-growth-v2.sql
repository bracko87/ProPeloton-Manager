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
