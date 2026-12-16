-- Actual pricing core and non-user policy/geography catalog copied read-only.
-- Synthetic teams, selections and balances only. Bonus and fatigue decoration stubs.
CREATE TABLE public.club_team_policies(club_id uuid PRIMARY KEY,flight_class text,hotel_level text,ground_transport text,logistics_support_level text,staff_accommodation_level text);
CREATE TABLE public.team_policy_option_catalog(policy_key text,option_code text,base_cost numeric,is_active boolean,PRIMARY KEY(policy_key,option_code));
INSERT INTO public.team_policy_option_catalog VALUES
('flight_class','business',500,true),
('flight_class','economy',200,true),
('flight_class','first',700,true),
('flight_class','premium_economy',300,true),
('ground_transport','premium_team_cars',100,true),
('ground_transport','rental_cars',60,true),
('ground_transport','standard_vans',30,true),
('hotel_level','budget',100,true),
('hotel_level','premium',400,true),
('hotel_level','standard',200,true),
('logistics_support_level','advanced',2000,true),
('logistics_support_level','basic',600,true),
('logistics_support_level','none',0,true),
('logistics_support_level','standard',1200,true),
('staff_accommodation_level','private_premium',400,true),
('staff_accommodation_level','private_standard',200,true),
('staff_accommodation_level','shared',100,true);
CREATE TABLE public.travel_country_geography_v1(country_code text PRIMARY KEY,latitude numeric,longitude numeric);
INSERT INTO public.travel_country_geography_v1 VALUES
('AU',-27.000000,133.000000),
('DE',51.000000,9.000000),
('FR',46.000000,2.000000),
('RS',44.016500,21.005900),
('US',38.000000,-97.000000);
CREATE TABLE public.club_staff(id uuid PRIMARY KEY,club_id uuid,is_active boolean,role_type text,staff_name text,salary_weekly bigint);
CREATE TABLE public.club_equipment_setup_presets(id uuid PRIMARY KEY,club_id uuid);
ALTER TABLE public.race_entry_rules ADD COLUMN participation_fee_cash bigint DEFAULT 1000;
CREATE FUNCTION public.get_race_travel_fatigue_preview_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"available":false}'::jsonb $$;
CREATE FUNCTION public.get_race_plan_bonus_preview_v2(uuid,uuid[],jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;
CREATE FUNCTION public.race_quote_attach_standardized_bonus_v1(jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT $1 $$;
CREATE OR REPLACE FUNCTION public.travel_region_from_country_v1(p_country_code text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  v_cc text := upper(btrim(coalesce(p_country_code, '')));
begin
  if v_cc = '' then
    return 'unknown';
  end if;

  if v_cc in (
    'AD','AL','AT','BA','BE','BG','BY','CH','CY','CZ','DE','DK','EE','ES',
    'FI','FR','GB','GR','HR','HU','IE','IS','IT','LI','LT','LU','LV','MC',
    'MD','ME','MK','MT','NL','NO','PL','PT','RO','RS','SE','SI','SK','UA','XK'
  ) then
    return 'europe';
  end if;

  if v_cc in ('AE','BH','IL','JO','KW','LB','OM','QA','SA','TR') then
    return 'middle_east';
  end if;

  if v_cc in ('DZ','EG','MA','TN') then
    return 'north_africa';
  end if;

  if v_cc in (
    'AO','BF','BI','BJ','BW','CD','CG','CI','CM','CV','DJ','ER','ET','GA','GH',
    'GM','GN','GQ','GW','KE','LR','LS','MG','ML','MR','MU','MW','MZ','NA','NE',
    'NG','RW','SC','SD','SL','SN','SO','SS','ST','SZ','TD','TG','TZ','UG','ZA','ZM','ZW'
  ) then
    return 'africa';
  end if;

  if v_cc in ('CA','MX','US') then
    return 'north_america';
  end if;

  if v_cc in ('AR','BO','BR','CL','CO','EC','GY','PE','PY','SR','UY','VE') then
    return 'south_america';
  end if;

  if v_cc in (
    'CN','HK','ID','IN','JP','KR','KZ','MY','PH','PK','SG','TH','TW','VN'
  ) then
    return 'asia';
  end if;

  if v_cc in ('AU','FJ','NZ','PG','TO') then
    return 'oceania';
  end if;

  return 'other';
end;
$function$;

CREATE OR REPLACE FUNCTION public.travel_country_distance_km_v2(p_origin_country_code text, p_destination_country_code text)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with origin as (
    select g.country_code, g.latitude::double precision as lat, g.longitude::double precision as lon
    from public.travel_country_geography_v1 g
    where g.country_code = upper(btrim(coalesce(p_origin_country_code, '')))
  ),
  destination as (
    select g.country_code, g.latitude::double precision as lat, g.longitude::double precision as lon
    from public.travel_country_geography_v1 g
    where g.country_code = upper(btrim(coalesce(p_destination_country_code, '')))
  ),
  calc as (
    select
      o.country_code as origin_code,
      d.country_code as destination_code,
      sin(radians(d.lat - o.lat) / 2.0) * sin(radians(d.lat - o.lat) / 2.0)
      + cos(radians(o.lat)) * cos(radians(d.lat))
        * sin(radians(d.lon - o.lon) / 2.0) * sin(radians(d.lon - o.lon) / 2.0) as a
    from origin o
    cross join destination d
  )
  select
    case
      when origin_code = destination_code then 0::numeric
      else round(
        (
          6371.0
          * 2.0
          * asin(sqrt(least(1.0, greatest(0.0, a))))
        )::numeric,
        0
      )
    end
  from calc;
$function$;

CREATE OR REPLACE FUNCTION public.travel_route_band_multiplier_v1(p_origin_country_code text, p_destination_country_code text)
 RETURNS TABLE(route_band text, route_multiplier numeric)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_origin text := upper(btrim(coalesce(p_origin_country_code, '')));
  v_dest text := upper(btrim(coalesce(p_destination_country_code, '')));
  v_distance numeric;
  v_origin_region text;
  v_dest_region text;
  v_band text := 'unknown_route';
  v_multiplier numeric := 2.00;
begin
  if v_origin = '' or v_dest = '' then
    return query select v_band, v_multiplier;
    return;
  end if;

  if v_origin = v_dest then
    return query select 'domestic'::text, 0.35::numeric;
    return;
  end if;

  v_distance := public.travel_country_distance_km_v2(v_origin, v_dest);

  if v_distance is not null then
    if v_distance <= 300 then
      v_band := 'nearby';
      v_multiplier := 0.50 + (v_distance / 3000.0);
    elsif v_distance <= 800 then
      v_band := 'short_haul';
      v_multiplier := 0.60 + ((v_distance - 300.0) * 0.0004);
    elsif v_distance <= 1500 then
      v_band := 'regional';
      v_multiplier := 0.80 + ((v_distance - 800.0) * 0.0003);
    elsif v_distance <= 3000 then
      v_band := 'medium_haul';
      v_multiplier := 1.01 + ((v_distance - 1500.0) * 0.0003);
    elsif v_distance <= 6000 then
      v_band := 'long_haul';
      v_multiplier := 1.46 + ((v_distance - 3000.0) * 0.00027);
    elsif v_distance <= 10000 then
      v_band := 'intercontinental';
      v_multiplier := 2.27 + ((v_distance - 6000.0) * 0.00024);
    else
      v_band := 'ultra_long_haul';
      v_multiplier := least(4.50, 3.23 + ((v_distance - 10000.0) * 0.00018));
    end if;

    return query select v_band, round(v_multiplier, 3);
    return;
  end if;

  -- Safe compatibility fallback for any future country code not yet in the
  -- geography table. This preserves the previous region-based behavior rather
  -- than failing or returning a zero cost.
  v_origin_region := public.travel_region_from_country_v1(v_origin);
  v_dest_region := public.travel_region_from_country_v1(v_dest);

  if v_origin_region = v_dest_region and v_origin_region not in ('unknown', 'other') then
    v_band := 'same_region_fallback';
    v_multiplier := 1.00;
  elsif (v_origin_region = 'oceania' or v_dest_region = 'oceania') then
    v_band := 'oceania_fallback';
    v_multiplier := 4.00;
  elsif v_origin_region in ('north_america','south_america','asia')
     or v_dest_region in ('north_america','south_america','asia') then
    v_band := 'longhaul_fallback';
    v_multiplier := 3.00;
  else
    v_band := 'international_fallback';
    v_multiplier := 2.00;
  end if;

  return query select v_band, v_multiplier;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_team_policy_trip_cost_estimate(p_club_id uuid, p_destination_country_code text, p_destination_region_name text, p_days integer, p_rider_count integer, p_staff_count integer)
 RETURNS TABLE(club_id uuid, rider_count integer, staff_count integer, days_count integer, travel_cost_total integer, accommodation_cost_total integer, logistics_cost_total integer, staff_accommodation_cost_total integer, total_cost integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_origin_country_code text;
  v_destination_country_code text := upper(btrim(coalesce(p_destination_country_code, '')));

  v_flight_class text := 'economy';
  v_hotel_level text := 'standard';
  v_ground_transport text := 'standard_vans';
  v_logistics_support_level text := 'none';
  v_staff_accommodation_level text := 'shared';

  v_flight_base integer;
  v_hotel_base integer;
  v_ground_base integer;
  v_logistics_base integer;
  v_staff_accommodation_base integer;

  v_route_band text;
  v_route_multiplier numeric := 2.00;

  v_travel_people integer := 0;
  v_travel_total integer := 0;
  v_accommodation_total integer := 0;
  v_logistics_total integer := 0;
  v_staff_accommodation_total integer := 0;
  v_days integer := greatest(coalesce(p_days, 0), 0);
begin
  -- Developing teams inherit the parent club's travel origin.
  select upper(
    coalesce(
      case
        when coalesce(c.club_type, 'main') = 'developing'
          then nullif(parent_c.country_code, '')
        else nullif(c.country_code, '')
      end,
      nullif(c.country_code, ''),
      'RS'
    )
  )
  into v_origin_country_code
  from public.clubs c
  left join public.clubs parent_c on parent_c.id = c.parent_club_id
  where c.id = p_club_id
  limit 1;

  if v_origin_country_code is null then
    raise exception 'Club not found for trip estimate: %', p_club_id;
  end if;

  select
    coalesce(ctp.flight_class, 'economy'),
    coalesce(ctp.hotel_level, 'standard'),
    coalesce(ctp.ground_transport, 'standard_vans'),
    coalesce(ctp.logistics_support_level, 'none'),
    coalesce(ctp.staff_accommodation_level, 'shared')
  into
    v_flight_class,
    v_hotel_level,
    v_ground_transport,
    v_logistics_support_level,
    v_staff_accommodation_level
  from public.club_team_policies ctp
  where ctp.club_id = p_club_id
  limit 1;

  v_flight_class := coalesce(v_flight_class, 'economy');
  v_hotel_level := coalesce(v_hotel_level, 'standard');
  v_ground_transport := coalesce(v_ground_transport, 'standard_vans');
  v_logistics_support_level := coalesce(v_logistics_support_level, 'none');
  v_staff_accommodation_level := coalesce(v_staff_accommodation_level, 'shared');

  select round(coalesce(t.base_cost, 0))::integer
  into v_flight_base
  from public.team_policy_option_catalog t
  where t.policy_key = 'flight_class'
    and t.option_code = v_flight_class
    and t.is_active = true
  limit 1;

  select round(coalesce(t.base_cost, 0))::integer
  into v_hotel_base
  from public.team_policy_option_catalog t
  where t.policy_key = 'hotel_level'
    and t.option_code = v_hotel_level
    and t.is_active = true
  limit 1;

  select round(coalesce(t.base_cost, 0))::integer
  into v_ground_base
  from public.team_policy_option_catalog t
  where t.policy_key = 'ground_transport'
    and t.option_code = v_ground_transport
    and t.is_active = true
  limit 1;

  select round(coalesce(t.base_cost, 0))::integer
  into v_logistics_base
  from public.team_policy_option_catalog t
  where t.policy_key = 'logistics_support_level'
    and t.option_code = v_logistics_support_level
    and t.is_active = true
  limit 1;

  select round(coalesce(t.base_cost, 0))::integer
  into v_staff_accommodation_base
  from public.team_policy_option_catalog t
  where t.policy_key = 'staff_accommodation_level'
    and t.option_code = v_staff_accommodation_level
    and t.is_active = true
  limit 1;

  -- Existing policy catalog values remain the canonical class/quality prices.
  v_flight_base := coalesce(
    v_flight_base,
    case v_flight_class
      when 'first' then 700
      when 'business' then 500
      when 'premium_economy' then 300
      else 200
    end
  );

  v_hotel_base := coalesce(
    v_hotel_base,
    case v_hotel_level
      when 'premium' then 400
      when 'standard' then 200
      else 100
    end
  );

  v_ground_base := coalesce(
    v_ground_base,
    case v_ground_transport
      when 'premium_team_cars' then 100
      when 'rental_cars' then 60
      when 'team_bus' then 80
      else 30
    end
  );

  v_logistics_base := coalesce(
    v_logistics_base,
    case v_logistics_support_level
      when 'advanced' then 2000
      when 'standard' then 1200
      when 'basic' then 600
      else 0
    end
  );

  v_staff_accommodation_base := coalesce(
    v_staff_accommodation_base,
    case v_staff_accommodation_level
      when 'private_premium' then 400
      when 'private_standard' then 200
      when 'shared' then 100
      else 0
    end
  );

  select rb.route_band, rb.route_multiplier
  into v_route_band, v_route_multiplier
  from public.travel_route_band_multiplier_v1(
    v_origin_country_code,
    v_destination_country_code
  ) rb
  limit 1;

  v_route_multiplier := coalesce(v_route_multiplier, 2.00);

  v_travel_people :=
    greatest(coalesce(p_rider_count, 0), 0)
    + greatest(coalesce(p_staff_count, 0), 0);

  -- Flight-class base price is now continuously scaled by approximate
  -- country-to-country distance; ground transport is charged per traveler.
  v_travel_total := round(
    (
      (coalesce(v_flight_base, 0)::numeric * v_route_multiplier)
      + coalesce(v_ground_base, 0)::numeric
    )
    * greatest(v_travel_people, 0)
  )::integer;

  v_accommodation_total := round(
    coalesce(v_hotel_base, 0)::numeric
    * v_days
    * greatest(coalesce(p_rider_count, 0), 0)
  )::integer;

  v_staff_accommodation_total := round(
    coalesce(v_staff_accommodation_base, 0)::numeric
    * v_days
    * greatest(coalesce(p_staff_count, 0), 0)
  )::integer;

  -- Preserve the existing logistics policy semantics. The travel unification
  -- changes route/ticket/asset transport, not unrelated policy economics.
  v_logistics_total := coalesce(v_logistics_base, 0);

  return query
  select
    p_club_id,
    coalesce(p_rider_count, 0),
    coalesce(p_staff_count, 0),
    v_days,
    coalesce(v_travel_total, 0),
    coalesce(v_accommodation_total, 0),
    coalesce(v_logistics_total, 0),
    coalesce(v_staff_accommodation_total, 0),
    coalesce(v_travel_total, 0)
      + coalesce(v_accommodation_total, 0)
      + coalesce(v_logistics_total, 0)
      + coalesce(v_staff_accommodation_total, 0);
end;
$function$;

CREATE OR REPLACE FUNCTION public.race_asset_transport_cost_for_club_v2(p_club_id uuid, p_destination_country_code text, p_asset_assignments jsonb, p_race_days integer)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_origin_country_code text;
  v_distance_km numeric;
  v_effective_distance_km numeric;
  v_freight_multiplier numeric := 1.00;
  v_days integer := greatest(coalesce(p_race_days, 1), 1);
  v_total numeric := 0;
begin
  select upper(
    coalesce(
      case
        when coalesce(c.club_type, 'main') = 'developing'
          then nullif(parent_c.country_code, '')
        else nullif(c.country_code, '')
      end,
      nullif(c.country_code, ''),
      'RS'
    )
  )
  into v_origin_country_code
  from public.clubs c
  left join public.clubs parent_c on parent_c.id = c.parent_club_id
  where c.id = p_club_id
  limit 1;

  if v_origin_country_code is null then
    raise exception 'Club not found for asset transport estimate: %', p_club_id;
  end if;

  v_distance_km := public.travel_country_distance_km_v2(
    v_origin_country_code,
    upper(btrim(coalesce(p_destination_country_code, '')))
  );

  v_effective_distance_km :=
    case
      when upper(btrim(coalesce(p_destination_country_code, ''))) = v_origin_country_code then 250
      when v_distance_km is null then 1500
      else greatest(v_distance_km, 100)
    end;

  v_freight_multiplier :=
    case
      when v_effective_distance_km > 10000 then 1.70
      when v_effective_distance_km > 6000 then 1.45
      when v_effective_distance_km > 3000 then 1.25
      else 1.00
    end;

  select coalesce(sum(
    case coalesce(elem->>'asset_key', '')
      when 'team_bus' then
        500 + (v_effective_distance_km * 2 * 0.18 * v_freight_multiplier) + (80 * v_days)
      when 'equipment_van' then
        350 + (v_effective_distance_km * 2 * 0.14 * v_freight_multiplier) + (60 * v_days)
      when 'mobile_workshop' then
        550 + (v_effective_distance_km * 2 * 0.20 * v_freight_multiplier) + (80 * v_days)
      when 'medical_van' then
        400 + (v_effective_distance_km * 2 * 0.16 * v_freight_multiplier) + (65 * v_days)
      when 'team_car' then
        220 + (v_effective_distance_km * 2 * 0.10 * v_freight_multiplier) + (45 * v_days)
      else
        300 + (v_effective_distance_km * 2 * 0.12 * v_freight_multiplier) + (50 * v_days)
    end
  ), 0)
  into v_total
  from jsonb_array_elements(coalesce(p_asset_assignments, '[]'::jsonb)) elem;

  -- Balance v1: asset transport was dominating the race package economy.
  -- Preserve all existing relative differences by asset type, distance and
  -- race duration, but halve the final transport charge globally.
  return round(v_total * 0.50)::bigint;
end;
$function$;

CREATE OR REPLACE FUNCTION public.race_prep_effective_rider_club_id_v1(p_owner_club_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_setting text;
  v_candidate uuid;
begin
  v_setting := nullif(
    current_setting(
      'app.race_prep_participating_club_id',
      true
    ),
    ''
  );

  if v_setting is null then
    return p_owner_club_id;
  end if;

  begin
    v_candidate := v_setting::uuid;
  exception
    when others then
      return p_owner_club_id;
  end;

  return coalesce(v_candidate, p_owner_club_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.race_prep_asset_is_available_for_window_v1(p_asset_key text, p_asset_id uuid, p_club_id uuid, p_race_start date, p_race_end date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_table_name text;
  v_asset jsonb;
  v_status text;
  v_condition numeric;
  v_assignment_locked boolean := false;
  v_assignment_id text;
  v_assignment_start date;
  v_assignment_end date;
begin
  if p_asset_id is null or p_club_id is null then
    return false;
  end if;

  v_table_name :=
    case p_asset_key
      when 'team_bus' then 'club_team_buses'
      when 'equipment_van' then 'club_equipment_vans'
      when 'mobile_workshop' then 'club_mobile_workshops'
      when 'medical_van' then 'club_medical_vans'
      when 'team_car' then 'club_team_cars'
      else null
    end;

  if v_table_name is null then
    return false;
  end if;

  execute format(
    'select to_jsonb(a) from public.%I a where a.id = $1 and a.club_id = $2',
    v_table_name
  )
  into v_asset
  using p_asset_id, p_club_id;

  if v_asset is null then
    return false;
  end if;

  v_condition := coalesce(nullif(v_asset->>'condition_percent', '')::numeric, 100);
  if v_condition < 30 then
    return false;
  end if;

  v_status := lower(coalesce(v_asset->>'status', 'available'));

  if v_status in (
    'broken',
    'maintenance',
    'needs_maintenance',
    'retired',
    'sold',
    'discarded',
    'unavailable',
    'out_of_service'
  ) then
    return false;
  end if;

  v_assignment_locked := coalesce(nullif(v_asset->>'assignment_locked', '')::boolean, false);
  v_assignment_id := nullif(
    coalesce(
      v_asset->>'current_assignment_id',
      v_asset->>'assignment_id',
      v_asset->>'assigned_to_id'
    ),
    ''
  );

  v_assignment_start := nullif(
    coalesce(
      v_asset->>'assignment_start_game_date',
      v_asset->>'current_assignment_start_game_date',
      v_asset->>'assigned_start_game_date',
      v_asset->>'assignment_start_date'
    ),
    ''
  )::date;

  v_assignment_end := nullif(
    coalesce(
      v_asset->>'assignment_end_game_date',
      v_asset->>'current_assignment_end_game_date',
      v_asset->>'assigned_end_game_date',
      v_asset->>'assignment_end_date'
    ),
    ''
  )::date;

  -- Completely free asset.
  if v_assignment_id is null
     and v_assignment_locked is false
     and v_status in ('available', 'ready', 'idle')
  then
    return true;
  end if;

  -- If assigned/locked but dates are present, only block overlapping windows.
  if v_assignment_start is not null and v_assignment_end is not null then
    if v_assignment_end < p_race_start or v_assignment_start > p_race_end then
      return true;
    end if;

    return false;
  end if;

  -- Asset has no active assignment metadata. Treat available/ready/idle as usable.
  if v_assignment_id is null
     and v_assignment_locked is false
     and v_status not in ('locked', 'assigned', 'booked', 'reserved')
  then
    return true;
  end if;

  -- If we cannot prove the assignment is non-overlapping, block it.
  return false;
exception
  when others then
    return false;
end;
$function$;
CREATE OR REPLACE FUNCTION private.fixture_legacy_quote(p_race_id uuid, p_club_id uuid, p_rider_ids uuid[] DEFAULT '{}'::uuid[], p_staff_ids uuid[] DEFAULT '{}'::uuid[], p_asset_assignments jsonb DEFAULT '[]'::jsonb, p_supply_reservations jsonb DEFAULT '{}'::jsonb, p_default_equipment_setup_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'finance'
AS $function$
declare
  v_today date;

  v_race jsonb;
  v_rules jsonb;
  v_entry jsonb;
  v_policies jsonb;

  v_race_start date;
  v_race_end date;
  v_race_days integer;
  v_setup_opens_on date;
  v_deadline_on date;

  v_min_riders integer;
  v_max_riders integer;
  v_rider_count integer;
  v_staff_count integer;
  v_asset_count integer;

  v_rider_validation jsonb := '[]'::jsonb;
  v_staff_validation jsonb := '[]'::jsonb;
  v_asset_validation jsonb := '[]'::jsonb;
  v_supply_validation jsonb := '[]'::jsonb;

  v_invalid_riders integer := 0;
  v_invalid_staff integer := 0;
  v_invalid_assets integer := 0;
  v_invalid_supplies integer := 0;

  v_errors jsonb := '[]'::jsonb;
  v_warnings jsonb := '[]'::jsonb;

  v_flight_base bigint := 120;
  v_hotel_per_day bigint := 70;
  v_ground_base bigint := 60;

  -- Central Team Policy trip-cost model for race booking-time quote.
  v_destination_country_code text;
  v_destination_region_name text;
  v_trip_estimate record;
  v_policy_travel_total bigint := 0;
  v_policy_accommodation_total bigint := 0;
  v_policy_logistics_total bigint := 0;
  v_policy_staff_accommodation_total bigint := 0;
  v_headcount integer := 0;
  v_staff_travel_share bigint := 0;

  v_participation_cost bigint := 0;
  v_rider_travel_cost bigint := 0;
  v_staff_travel_cost bigint := 0;
  v_asset_transport_cost bigint := 0;
  v_supplies_cost bigint := 0;
  v_operations_cost bigint := 0;
  v_total_cost bigint := 0;

  v_is_valid boolean := true;
begin
  if p_race_id is null then
    raise exception 'race_id is required';
  end if;

  if p_club_id is null then
    raise exception 'club_id is required';
  end if;

  if not public.can_read_club_v1(p_club_id) then
    raise exception 'Not allowed to read this club';
  end if;

  select public.get_current_game_date_date()
  into v_today;

  v_today := coalesce(v_today, current_date);

  select
    to_jsonb(r),
    to_jsonb(rer),
    to_jsonb(rte)
  into
    v_race,
    v_rules,
    v_entry
  from public.races r
  join public.race_entry_rules rer
    on rer.race_id = r.id
  left join public.race_team_entries rte
    on rte.race_id = r.id
   and rte.club_id = p_club_id
  where r.id = p_race_id;

  if v_race is null then
    raise exception 'Race not found';
  end if;

  if v_entry is null or coalesce(v_entry->>'status', '') <> 'accepted' then
    v_errors := v_errors || jsonb_build_array(
      'Club does not have an accepted entry for this race.'
    );
  end if;

  v_race_start := (v_race->>'start_date')::date;
  v_race_end := (v_race->>'end_date')::date;
  v_race_days := greatest((v_race_end - v_race_start + 1), 1);

  v_setup_opens_on := v_race_start - 15;

  v_deadline_on :=
    coalesce(
      nullif(v_rules->>'rider_submission_deadline', '')::date,
      v_race_start - 3
    );

  v_min_riders :=
    coalesce(nullif(v_rules->>'min_riders_per_team', '')::integer, 0);

  v_max_riders :=
    coalesce(nullif(v_rules->>'max_riders_per_team', '')::integer, 99);

  v_rider_count := coalesce(array_length(p_rider_ids, 1), 0);
  v_staff_count := coalesce(array_length(p_staff_ids, 1), 0);

  select coalesce(count(*), 0)
  into v_asset_count
  from jsonb_array_elements(coalesce(p_asset_assignments, '[]'::jsonb));

  -- ------------------------------------------------------------
  -- Policy snapshot
  -- ------------------------------------------------------------

  select coalesce(to_jsonb(ctp), '{}'::jsonb)
  into v_policies
  from public.club_team_policies ctp
  where ctp.club_id = p_club_id;

  v_policies := coalesce(v_policies, '{}'::jsonb);

  -- ------------------------------------------------------------
  -- Window validation
  -- ------------------------------------------------------------

  if v_today < v_setup_opens_on then
    v_errors := v_errors || jsonb_build_array(
      'Race Package is not open yet.'
    );
  end if;

  if v_today > v_deadline_on then
    v_errors := v_errors || jsonb_build_array(
      'Rider submission deadline has passed.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Rider validation
  -- ------------------------------------------------------------

  if v_rider_count < v_min_riders or v_rider_count > v_max_riders then
    v_errors := v_errors || jsonb_build_array(
      format(
        'Selected rider count %s is outside allowed range %s-%s.',
        v_rider_count,
        v_min_riders,
        v_max_riders
      )
    );
  end if;

  with selected_riders as (
    select unnest(p_rider_ids) as rider_id
  ),
  rider_checks as (
    select
      sr.rider_id,
      cr.club_id is not null as belongs_to_club,
      r.id is not null as rider_exists,
      coalesce(r.availability_status::text, 'fit') as availability_status,
      coalesce(r.fatigue, 0) as fatigue,
      exists (
        select 1
        from public.rider_health_cases rhc
        where rhc.rider_id = sr.rider_id
          and rhc.status in ('active', 'recovering')
          and rhc.selection_blocked = true
      ) as has_blocking_health_case,
      exists (
        select 1
        from public.race_preparation_riders rpr
        join public.race_preparations rp
          on rp.id = rpr.race_preparation_id
        join public.races other_race
          on other_race.id = rp.race_id
        where rpr.rider_id = sr.rider_id
          and rp.club_id = p_club_id
          and rp.race_id <> p_race_id
          and rp.status in ('submitted', 'locked', 'auto_defaulted', 'sent_to_engine')
          and other_race.start_date <= v_race_end
          and other_race.end_date >= v_race_start
      ) as has_overlapping_race
    from selected_riders sr
    left join public.club_riders cr
      on cr.rider_id = sr.rider_id
     and cr.club_id = public.race_prep_effective_rider_club_id_v1(p_club_id)
    left join public.riders r
      on r.id = sr.rider_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'rider_id', rider_id,
        'belongs_to_club', belongs_to_club,
        'rider_exists', rider_exists,
        'availability_status', availability_status,
        'fatigue', fatigue,
        'has_blocking_health_case', has_blocking_health_case,
        'has_overlapping_race', has_overlapping_race,
        'is_valid',
          rider_exists
          and belongs_to_club
          and availability_status not in ('injured', 'sick')
          and not has_blocking_health_case
          and not has_overlapping_race
      )
      order by rider_id
    ),
    '[]'::jsonb
  )
  into v_rider_validation
  from rider_checks;

  select count(*)
  into v_invalid_riders
  from jsonb_array_elements(v_rider_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_riders > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected rider(s) are not eligible.', v_invalid_riders)
    );
  end if;

  -- ------------------------------------------------------------
  -- Staff validation
  -- Allowed race staff only:
  -- sport_director, team_doctor, physio, mechanic
  -- ------------------------------------------------------------

  with selected_staff as (
    select unnest(p_staff_ids) as staff_id
  ),
  staff_checks as (
    select
      ss.staff_id,
      cs.club_id is not null as belongs_to_club,
      cs.is_active,
      cs.role_type,
      cs.staff_name,
      cs.salary_weekly,
      cs.role_type in ('sport_director', 'team_doctor', 'physio', 'mechanic') as allowed_race_role
    from selected_staff ss
    left join public.club_staff cs
      on cs.id = ss.staff_id
     and cs.club_id = p_club_id
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'staff_id', staff_id,
        'staff_name', staff_name,
        'role_type', role_type,
        'belongs_to_club', belongs_to_club,
        'is_active', is_active,
        'allowed_race_role', allowed_race_role,
        'salary_weekly', salary_weekly,
        'is_valid',
          belongs_to_club
          and coalesce(is_active, false)
          and allowed_race_role
      )
      order by role_type, staff_name
    ),
    '[]'::jsonb
  )
  into v_staff_validation
  from staff_checks;

  select count(*)
  into v_invalid_staff
  from jsonb_array_elements(v_staff_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_staff > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected staff member(s) are not valid race staff.', v_invalid_staff)
    );
  end if;

  if not exists (
    select 1
    from jsonb_array_elements(v_staff_validation) x
    where x->>'role_type' = 'sport_director'
      and coalesce((x->>'is_valid')::boolean, false) = true
  ) then
    v_warnings := v_warnings || jsonb_build_array(
      'No Sport Director selected. Tactics execution may be weaker.'
    );
  end if;

  if not exists (
    select 1
    from jsonb_array_elements(v_staff_validation) x
    where x->>'role_type' = 'mechanic'
      and coalesce((x->>'is_valid')::boolean, false) = true
  ) then
    v_warnings := v_warnings || jsonb_build_array(
      'No Mechanic selected. Mechanical and equipment support may be weaker.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Asset validation
  -- Race-level assets:
  -- team_bus, equipment_van, mobile_workshop, medical_van, team_car.
  -- Assets are only blocked if their current assignment overlaps this race window.
  -- ------------------------------------------------------------

  with selected_assets as (
    select
      elem->>'asset_key' as asset_key,
      coalesce(nullif(elem->>'asset_slot_key', ''), elem->>'asset_key') as asset_slot_key,
      nullif(elem->>'asset_id', '')::uuid as asset_id
    from jsonb_array_elements(coalesce(p_asset_assignments, '[]'::jsonb)) elem
  ),
  asset_checks as (
    select
      sa.asset_key,
      sa.asset_slot_key,
      sa.asset_id,
      (
        sa.asset_key in ('team_bus', 'equipment_van', 'mobile_workshop', 'medical_van', 'team_car')
        and sa.asset_slot_key in (
          'team_bus',
          'equipment_van',
          'mobile_workshop',
          'medical_van',
          'team_car_1',
          'team_car_2',
          'team_car_3'
        )
        and (
          (sa.asset_key <> 'team_car' and sa.asset_slot_key = sa.asset_key)
          or
          (sa.asset_key = 'team_car' and sa.asset_slot_key in ('team_car_1', 'team_car_2', 'team_car_3'))
        )
        and public.race_prep_asset_is_available_for_window_v1(
          sa.asset_key,
          sa.asset_id,
          p_club_id,
          v_race_start,
          v_race_end
        )
      ) as is_valid
    from selected_assets sa
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'asset_key', asset_key,
        'asset_slot_key', asset_slot_key,
        'asset_id', asset_id,
        'is_valid', is_valid
      )
      order by asset_slot_key
    ),
    '[]'::jsonb
  )
  into v_asset_validation
  from asset_checks;

  select count(*)
  into v_invalid_assets
  from jsonb_array_elements(v_asset_validation) x
  where coalesce((x->>'is_valid')::boolean, false) = false;

  if v_invalid_assets > 0 then
    v_errors := v_errors || jsonb_build_array(
      format('%s selected asset(s) are not available, not valid, or already assigned to an overlapping race.', v_invalid_assets)
    );
  end if;

  if v_asset_count = 0 then
    v_warnings := v_warnings || jsonb_build_array(
      'No race-level assets selected.'
    );
  end if;

  -- ------------------------------------------------------------
  -- Default equipment setup validation
  -- ------------------------------------------------------------

  if p_default_equipment_setup_id is not null
     and not exists (
       select 1
       from public.club_equipment_setup_presets cesp
       where cesp.id = p_default_equipment_setup_id
         and cesp.club_id = p_club_id
     )
  then
    v_errors := v_errors || jsonb_build_array(
      'Default equipment setup does not belong to this club.'
    );
  end if;

  -- ------------------------------------------------------------

  -- ------------------------------------------------------------
  -- Policy-based cost model v2
  --
  -- Booking-time race policy costs.
  -- No day-1 policy charging is used.
  --
  -- The race quote now uses the central Team Policy trip estimator:
  --   get_team_policy_trip_cost_estimate(...)
  --
  -- submit_race_preparation_v1() already charges the final total
  -- once when the Race Plan is submitted/finalized.
  -- ------------------------------------------------------------

  v_participation_cost :=
    coalesce(nullif(v_rules->>'participation_fee_cash', '')::bigint, 0);

  v_destination_country_code :=
    nullif(
      coalesce(
        v_race->>'country_code',
        v_race->>'host_country_code'
      ),
      ''
    );

  v_destination_region_name :=
    nullif(
      coalesce(
        v_race->'metadata'->>'region',
        v_race->>'region'
      ),
      ''
    );

  select *
  into v_trip_estimate
  from public.get_team_policy_trip_cost_estimate(
    p_club_id,
    coalesce(v_destination_country_code, ''),
    coalesce(v_destination_region_name, ''),
    v_race_days,
    v_rider_count,
    v_staff_count
  );

  v_policy_travel_total :=
    coalesce(v_trip_estimate.travel_cost_total, 0)::bigint;

  v_policy_accommodation_total :=
    coalesce(v_trip_estimate.accommodation_cost_total, 0)::bigint;

  v_policy_logistics_total :=
    coalesce(v_trip_estimate.logistics_cost_total, 0)::bigint;

  v_policy_staff_accommodation_total :=
    coalesce(v_trip_estimate.staff_accommodation_cost_total, 0)::bigint;

  /*
    Existing race_preparations columns are:
      travel_cost_cash
      staff_travel_cost_cash
      operations_cost_cash

    The central policy estimator returns cleaner policy components:
      travel
      rider accommodation
      logistics
      staff accommodation

    To stay backward-compatible with existing columns:
      - rider_travel_cost_cash receives rider share of travel + rider accommodation
      - staff_travel_cost_cash receives staff share of travel + staff accommodation
      - operations_cost_cash receives logistics
  */

  v_headcount := greatest(v_rider_count + v_staff_count, 1);

  v_staff_travel_share :=
    case
      when v_staff_count > 0 then
        round(
          (v_policy_travel_total::numeric * v_staff_count::numeric)
          / v_headcount::numeric
        )::bigint
      else 0
    end;

  v_rider_travel_cost :=
    greatest(v_policy_travel_total - v_staff_travel_share, 0)
    + v_policy_accommodation_total;

  v_staff_travel_cost :=
    v_staff_travel_share
    + v_policy_staff_accommodation_total;

  v_asset_transport_cost := public.race_asset_transport_cost_for_club_v2(p_club_id, coalesce(v_destination_country_code, ''), coalesce(p_asset_assignments, '[]'::jsonb), v_race_days);

  v_supplies_cost := 0;

  v_operations_cost :=
    v_policy_logistics_total;

  v_total_cost :=
    v_participation_cost
    + v_rider_travel_cost
    + v_staff_travel_cost
    + v_asset_transport_cost
    + v_supplies_cost
    + v_operations_cost;

  v_is_valid := jsonb_array_length(v_errors) = 0;

  return jsonb_build_object(
    'is_valid', v_is_valid,
    'current_game_date', v_today,

    'race_id', p_race_id,
    'club_id', p_club_id,
    'entry', v_entry,
    'race', v_race,
    'entry_rules', v_rules,

    'race_window', jsonb_build_object(
      'setup_opens_on', v_setup_opens_on,
      'rider_submission_deadline_on', v_deadline_on,
      'race_start', v_race_start,
      'race_end', v_race_end,
      'race_days', v_race_days,
      'status',
        case
          when v_today < v_setup_opens_on then 'not_open'
          when v_today > v_deadline_on then 'closed'
          else 'open'
        end
    ),

    'rider_rules', jsonb_build_object(
      'min_riders', v_min_riders,
      'max_riders', v_max_riders,
      'selected_riders', v_rider_count
    ),

    'rider_validation', v_rider_validation,
    'staff_validation', v_staff_validation,
    'asset_validation', v_asset_validation,
    'supply_validation', v_supply_validation,

    'team_policies_snapshot', v_policies,

    'cost_breakdown', jsonb_build_object(
      'participation_cost_cash', v_participation_cost,
      'rider_travel_cost_cash', v_rider_travel_cost,
      'staff_travel_cost_cash', v_staff_travel_cost,
      'asset_transport_cost_cash', v_asset_transport_cost,
      'supplies_cost_cash', v_supplies_cost,
      'operations_cost_cash', v_operations_cost,
      'policy_travel_cost_cash', v_policy_travel_total,
      'policy_accommodation_cost_cash', v_policy_accommodation_total,
      'policy_logistics_cost_cash', v_policy_logistics_total,
      'policy_staff_accommodation_cost_cash', v_policy_staff_accommodation_total,
      'policy_trip_total_cost_cash',
        v_policy_travel_total
        + v_policy_accommodation_total
        + v_policy_logistics_total
        + v_policy_staff_accommodation_total,
      'total_cost_cash', v_total_cost
    ),

    'errors', v_errors,
    'warnings', v_warnings
  );
end;
$function$;
-- Replace earlier fixed-cost wrapper fixture with exact current production wrapper.
DROP FUNCTION public.quote_race_preparation_with_bonus_v1(uuid,uuid,uuid[],uuid[],jsonb,jsonb,uuid);
CREATE OR REPLACE FUNCTION public.quote_race_preparation_with_bonus_v1(p_race_id uuid, p_club_id uuid, p_rider_ids uuid[] DEFAULT '{}'::uuid[], p_staff_ids uuid[] DEFAULT '{}'::uuid[], p_asset_assignments jsonb DEFAULT '[]'::jsonb, p_supply_reservations jsonb DEFAULT '{}'::jsonb, p_default_equipment_setup_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote jsonb;
  v_bonus_preview jsonb;
  v_travel_fatigue_preview jsonb;
  v_travel_warning text;
begin
  v_quote := public.quote_race_preparation_v1(
    p_race_id,
    p_club_id,
    coalesce(p_rider_ids, '{}'::uuid[]),
    coalesce(p_staff_ids, '{}'::uuid[]),
    coalesce(p_asset_assignments, '[]'::jsonb),
    coalesce(p_supply_reservations, '{}'::jsonb),
    p_default_equipment_setup_id
  );

  v_travel_fatigue_preview := public.get_race_travel_fatigue_preview_v1(
    p_race_id,
    p_club_id
  );

  v_quote := coalesce(v_quote, '{}'::jsonb)
    || jsonb_build_object(
      'travel_fatigue_preview',
      coalesce(v_travel_fatigue_preview, '{}'::jsonb)
    );

  if coalesce((v_travel_fatigue_preview->>'available')::boolean, false)
     and coalesce((v_travel_fatigue_preview->>'net_travel_fatigue')::integer, 0) > 0
  then
    v_travel_warning := nullif(v_travel_fatigue_preview->>'message', '');
    if v_travel_warning is not null then
      v_quote := jsonb_set(
        v_quote,
        '{warnings}',
        coalesce(v_quote->'warnings', '[]'::jsonb)
          || jsonb_build_array(v_travel_warning),
        true
      );
    end if;
  end if;

  v_bonus_preview := public.get_race_plan_bonus_preview_v2(
    p_club_id,
    coalesce(p_staff_ids, '{}'::uuid[]),
    coalesce(p_asset_assignments, '[]'::jsonb)
  );

  v_quote := coalesce(v_quote, '{}'::jsonb)
    || jsonb_build_object(
      'bonus_preview',
      coalesce(v_bonus_preview, '{}'::jsonb)
    );

  v_quote := public.race_quote_attach_standardized_bonus_v1(v_quote);

  return v_quote;
end;
$function$;
