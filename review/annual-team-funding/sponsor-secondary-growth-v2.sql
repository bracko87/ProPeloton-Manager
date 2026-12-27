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

  -- Season-scaled bounds keep reruns idempotent: existing in-range values are preserved.
  v_min := round(v_min::numeric * power(1.05::numeric,greatest(0,new.season_number-1)))::bigint;
  v_max := round(v_max::numeric * power(1.05::numeric,greatest(0,new.season_number-1)))::bigint;

  if coalesce(v_max,0)<=0 then
    return new;
  end if;

  if new.full_season_guaranteed_amount is null
     or new.full_season_guaranteed_amount < v_min
     or new.full_season_guaranteed_amount > v_max then
    new.full_season_guaranteed_amount := round(public.sponsor_roll_secondary_full_guaranteed(v_tier)::numeric * power(1.05::numeric,greatest(0,new.season_number-1)))::bigint;
  end if;

  v_factor := greatest(0.01,least(1.0,coalesce(new.proration_factor,1.0)));
  v_coverage := greatest(1,coalesce(new.coverage_months,12));

  new.full_season_bonus_pool_amount := 0;
  new.guaranteed_amount := round(new.full_season_guaranteed_amount::numeric * v_factor)::bigint;
  new.bonus_pool_amount := 0;
  new.monthly_amount := round(new.guaranteed_amount::numeric / v_coverage)::bigint;
  new.metadata := coalesce(new.metadata,'{}'::jsonb) || jsonb_build_object(
    'secondary_economic_model_version','v3_annual_growth_5pct',
    'secondary_full_season_min',v_min,
    'secondary_full_season_max',v_max,
    'annual_growth_rate_pct',5,
    'annual_growth_factor',power(1.05::numeric,greatest(0,new.season_number-1)),
    'secondary_balance_guard_applied_at',now()
  );

  return new;
end;
$function$;
