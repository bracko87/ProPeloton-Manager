CREATE OR REPLACE FUNCTION public.equipment_get_inventory(p_club_id uuid, p_equipment_category text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_search text DEFAULT NULL::text, p_sort text DEFAULT 'condition_asc'::text, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_limit integer;
  v_offset integer;
  v_sort text;
  v_total_count integer := 0;
  v_items jsonb := '[]'::jsonb;
begin
  v_club_id := public.equipment_assert_club_access(p_club_id);

  -- Honor the caller's requested page size; do not cap owned inventory.
  v_limit := greatest(coalesce(p_limit, 20), 1);
  v_offset := greatest(coalesce(p_offset, 0), 0);
  v_sort := coalesce(nullif(trim(p_sort), ''), 'condition_asc');

  with filtered as (
    select
      cei.id,
      cei.club_id,
      cei.catalog_item_id,
      ec.item_key,
      cei.equipment_category,
      cei.display_name,
      cei.brand_company_id,
      sc.name as brand_name,
      cei.quality_score,
      cei.durability_score,
      cei.condition_percent,
      cei.status,
      cei.purchase_cost_cash,
      cei.current_value_cash,
      cei.total_race_days,
      cei.total_distance_km,
      cei.assigned_rider_id,
      coalesce(r.display_name, trim(coalesce(r.first_name, '') || ' ' || coalesce(r.last_name, ''))) as assigned_rider_name,
      cei.acquired_game_date,
      cei.last_used_game_date,
      cei.sold_game_date,
      cei.discarded_game_date,
      ec.effects,
      cei.metadata,
      exists (
        select 1
        from public.club_equipment_default_setup ds
        where ds.club_id = cei.club_id
          and cei.id in (
            ds.frame_item_id,
            ds.wheelset_item_id,
            ds.tires_item_id,
            ds.groupset_item_id,
            ds.helmet_item_id,
            ds.shoes_item_id
          )
      ) as used_in_default_setup
    from public.club_equipment_inventory cei
    join public.equipment_catalog ec
      on ec.id = cei.catalog_item_id
    left join public.sponsor_companies sc
      on sc.id = cei.brand_company_id
    left join public.riders r
      on r.id = cei.assigned_rider_id
    where cei.club_id = v_club_id
      and (
        p_equipment_category is null
        or p_equipment_category = ''
        or cei.equipment_category = p_equipment_category
      )
      and (
        p_status is null
        or p_status = ''
        or cei.status = p_status
      )
      and (
        p_search is null
        or trim(p_search) = ''
        or cei.display_name ilike '%' || trim(p_search) || '%'
        or ec.item_key ilike '%' || trim(p_search) || '%'
        or sc.name ilike '%' || trim(p_search) || '%'
      )
  ),
  counted as (
    select count(*)::integer as total_count
    from filtered
  ),
  ordered as (
    select *
    from filtered
    order by
      case when v_sort = 'condition_asc' then condition_percent end asc nulls last,
      case when v_sort = 'condition_desc' then condition_percent end desc nulls last,
      case when v_sort = 'price_asc' then purchase_cost_cash end asc nulls last,
      case when v_sort = 'price_desc' then purchase_cost_cash end desc nulls last,
      case when v_sort = 'quality_desc' then quality_score end desc nulls last,
      case when v_sort = 'quality_asc' then quality_score end asc nulls last,
      case when v_sort = 'race_days_desc' then total_race_days end desc nulls last,
      case when v_sort = 'race_days_asc' then total_race_days end asc nulls last,
      equipment_category asc,
      display_name asc,
      id asc
    limit v_limit
    offset v_offset
  )
  select
    coalesce((select total_count from counted), 0),
    coalesce(jsonb_agg(to_jsonb(ordered)), '[]'::jsonb)
  into
    v_total_count,
    v_items
  from ordered;

  return jsonb_build_object(
    'club_id', v_club_id,
    'filters', jsonb_build_object(
      'equipment_category', p_equipment_category,
      'status', p_status,
      'search', p_search,
      'sort', v_sort,
      'limit', v_limit,
      'offset', v_offset
    ),
    'total_count', v_total_count,
    'items', v_items
  );
end;
$function$;
