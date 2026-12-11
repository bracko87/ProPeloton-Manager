-- Prevent invalid zero-value sales and serialize competing actions on the same inventory item.
CREATE OR REPLACE FUNCTION public.equipment_discard_item(p_club_id uuid, p_inventory_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_owner_user_id uuid;
  v_item public.club_equipment_inventory%rowtype;
  v_current_game_date date;
begin
  -- SAT-08: server clock and exact club check before ANY inventory mutation.
  if public.saturn_test_account_requires_guard_v1()
    and not public.saturn_test_account_can_mutate_v1(p_club_id) then
    raise exception 'Test account expired or cannot change this club equipment'
      using errcode='42501';
  end if;

  v_club_id := public.equipment_assert_club_access(p_club_id);

  -- Lock the item before checking its status or creating a finance entry.
  perform 1 from public.club_equipment_inventory
  where id = p_inventory_item_id and club_id = v_club_id
  for update;
  if not found then
    raise exception 'Equipment item not found for this club';
  end if;

  select *
  into v_item
  from public.club_equipment_inventory
  where id = p_inventory_item_id
    and club_id = v_club_id;

  if not found then
    raise exception 'Equipment item not found for this club';
  end if;

  if v_item.status = 'sold' then
    raise exception 'Equipment item is already sold';
  elsif v_item.status = 'discarded' then
    raise exception 'Equipment item is already discarded';
  elsif v_item.status = 'assigned' then
    raise exception 'Assigned equipment cannot be discarded';
  elsif v_item.status = 'in_maintenance' then
    raise exception 'Equipment item in maintenance cannot be discarded';
  end if;

  v_current_game_date := public.get_current_game_date_date();

  select owner_user_id
  into v_owner_user_id
  from public.clubs
  where id = v_club_id;

  update public.club_equipment_inventory
  set
    status = 'discarded',
    discarded_game_date = v_current_game_date,
    assigned_rider_id = null,
    current_value_cash = 0,
    metadata = metadata || jsonb_build_object(
      'discarded_at', now(),
      'discarded_game_date', v_current_game_date,
      'discard_reason', 'manual_discard'
    ),
    updated_at = now()
  where id = p_inventory_item_id
    and club_id = v_club_id;

  if v_owner_user_id is not null then
    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'EQUIPMENT_DISCARDED',
      'Equipment Discarded',
      v_item.display_name || ' was discarded.',
      '#/dashboard/equipment',
      jsonb_build_object(
        'club_id', v_club_id,
        'inventory_item_id', p_inventory_item_id
      )
    );
  end if;

  return jsonb_build_object(
    'ok', true,
    'club_id', v_club_id,
    'inventory_item_id', p_inventory_item_id,
    'discarded_game_date', v_current_game_date
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.equipment_quote_sale(p_club_id uuid, p_inventory_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_item public.club_equipment_inventory%rowtype;
  v_catalog public.equipment_catalog%rowtype;

  v_sale_value_cash bigint := 0;
  v_base_sale_value_cash bigint := 0;
  v_min_sale_value_cash bigint := 0;

  v_can_sell boolean := true;
  v_reason text := null;
begin
  v_club_id := public.equipment_assert_club_access(p_club_id);

  select *
  into v_item
  from public.club_equipment_inventory
  where id = p_inventory_item_id
    and club_id = v_club_id;

  if not found then
    raise exception 'Equipment item not found for this club';
  end if;

  select *
  into v_catalog
  from public.equipment_catalog
  where id = v_item.catalog_item_id;

  if not found then
    raise exception 'Equipment catalog item not found';
  end if;

  v_base_sale_value_cash :=
    floor(
      v_item.purchase_cost_cash
      * (v_catalog.resale_pct / 100.0)
      * (coalesce(v_item.condition_percent, 0) / 100.0)
    )::bigint;

  v_min_sale_value_cash :=
    floor(v_item.purchase_cost_cash * 0.10)::bigint;

  v_sale_value_cash := greatest(v_base_sale_value_cash, v_min_sale_value_cash, 0);

  if v_item.status = 'sold' then
    v_can_sell := false;
    v_reason := 'Equipment item is already sold';
  elsif v_item.status = 'discarded' then
    v_can_sell := false;
    v_reason := 'Equipment item is discarded';
  elsif v_item.status = 'assigned' then
    v_can_sell := false;
    v_reason := 'Assigned equipment cannot be sold';
  elsif v_item.status = 'in_maintenance' then
    v_can_sell := false;
    v_reason := 'Equipment item is in maintenance';
  elsif v_sale_value_cash <= 0 then
    v_can_sell := false;
    v_reason := 'Equipment has no resale value. Use Discard instead.';
  end if;

  return jsonb_build_object(
    'club_id', v_club_id,
    'inventory_item_id', v_item.id,
    'display_name', v_item.display_name,
    'equipment_category', v_item.equipment_category,
    'status', v_item.status,
    'condition_percent', v_item.condition_percent,
    'purchase_cost_cash', v_item.purchase_cost_cash,
    'resale_pct', v_catalog.resale_pct,
    'base_sale_value_cash', v_base_sale_value_cash,
    'min_sale_value_cash', v_min_sale_value_cash,
    'sale_value_cash', v_sale_value_cash,
    'can_sell', v_can_sell,
    'reason', v_reason
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.equipment_sell_item(p_club_id uuid, p_inventory_item_id uuid, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_owner_user_id uuid;
  v_quote jsonb;
  v_sale_value_cash bigint;
  v_finance_tx_id uuid;
  v_current_game_date date;
  v_idempotency_key text;
  v_existing_item jsonb;
begin
  -- Saturn unconverted lifecycle guard: run BEFORE equipment, finance,
  -- Coins or any other player-initiated mutation; preserve regular account
  -- behavior, including completed original-UUID email/Google conversion.
  if public.saturn_test_account_requires_guard_v1()
     and not public.saturn_test_account_can_mutate_v1(p_club_id) then
    raise exception 'Test account expired or not authorized for equipment'
      using errcode='42501';
  end if;

  v_club_id := public.equipment_assert_club_access(p_club_id);

  -- Lock the item before checking its status or creating a finance entry.
  perform 1 from public.club_equipment_inventory
  where id = p_inventory_item_id and club_id = v_club_id
  for update;
  if not found then
    raise exception 'Equipment item not found for this club';
  end if;
  -- A sale is a one-time event. Do not let a new browser request ID credit it twice.
  v_idempotency_key := 'equipment-sale-v1:' || p_inventory_item_id::text;

  if v_idempotency_key is not null then
    select to_jsonb(cei)
    into v_existing_item
    from public.club_equipment_inventory cei
    where cei.club_id = v_club_id
      and cei.id = p_inventory_item_id
      and cei.metadata->>'sale_idempotency_key' = v_idempotency_key
    limit 1;

    if v_existing_item is not null then
      return jsonb_build_object(
        'ok', true,
        'idempotent', true,
        'club_id', v_club_id,
        'item', v_existing_item
      );
    end if;
  end if;

  v_quote := public.equipment_quote_sale(v_club_id, p_inventory_item_id);

  if coalesce((v_quote->>'can_sell')::boolean, false) is not true then
    raise exception 'Cannot sell equipment: %', coalesce(v_quote->>'reason', 'unknown reason');
  end if;

  v_sale_value_cash := (v_quote->>'sale_value_cash')::bigint;
  v_current_game_date := public.get_current_game_date_date();

  select owner_user_id
  into v_owner_user_id
  from public.clubs
  where id = v_club_id;

  perform set_config('finance.internal', '1', true);

  v_finance_tx_id := public.finance_credit_to_club(
    v_club_id,
    v_sale_value_cash,
    'equipment_sale',
    'SINK',
    coalesce(v_idempotency_key, 'equipment_sale:' || p_inventory_item_id::text || ':' || gen_random_uuid()::text),
    jsonb_build_object(
      'inventory_item_id', p_inventory_item_id,
      'quote', v_quote,
      'source', 'equipment_sell_item'
    )
  );

  update public.club_equipment_inventory
  set
    status = 'sold',
    sold_game_date = v_current_game_date,
    assigned_rider_id = null,
    current_value_cash = 0,
    metadata = metadata || jsonb_build_object(
      'sale_idempotency_key', v_idempotency_key,
      'sale_value_cash', v_sale_value_cash,
      'sale_finance_transaction_id', v_finance_tx_id,
      'sold_at', now(),
      'sold_game_date', v_current_game_date
    ),
    updated_at = now()
  where id = p_inventory_item_id
    and club_id = v_club_id;

  if v_owner_user_id is not null then
    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'EQUIPMENT_SOLD',
      'Equipment Sold',
      coalesce(v_quote->>'display_name', 'Equipment') || ' sold.',
      '#/dashboard/equipment',
      jsonb_build_object(
        'club_id', v_club_id,
        'inventory_item_id', p_inventory_item_id,
        'sale_value_cash', v_sale_value_cash,
        'finance_transaction_id', v_finance_tx_id
      )
    );
  end if;

  return jsonb_build_object(
    'ok', true,
    'club_id', v_club_id,
    'inventory_item_id', p_inventory_item_id,
    'sale_value_cash', v_sale_value_cash,
    'finance_transaction_id', v_finance_tx_id,
    'sold_game_date', v_current_game_date,
    'quote', v_quote
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.equipment_start_maintenance(p_club_id uuid, p_inventory_item_id uuid, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_club_id uuid;
  v_owner_user_id uuid;
  v_quote jsonb;
  v_current_game_date date;
  v_complete_game_date date;

  v_cost_cash bigint;
  v_duration_game_days integer;
  v_condition_before numeric;
  v_condition_after numeric := 100;

  v_finance_tx_id uuid;
  v_job_id uuid;
  v_idempotency_key text;
  v_existing_job jsonb;
begin
  -- Saturn unconverted lifecycle guard: run BEFORE equipment, finance,
  -- Coins or any other player-initiated mutation; preserve regular account
  -- behavior, including completed original-UUID email/Google conversion.
  if public.saturn_test_account_requires_guard_v1()
     and not public.saturn_test_account_can_mutate_v1(p_club_id) then
    raise exception 'Test account expired or not authorized for equipment'
      using errcode='42501';
  end if;

  v_club_id := public.equipment_assert_club_access(p_club_id);

  -- Lock the item before checking its status or creating a finance entry.
  perform 1 from public.club_equipment_inventory
  where id = p_inventory_item_id and club_id = v_club_id
  for update;
  if not found then
    raise exception 'Equipment item not found for this club';
  end if;
  v_idempotency_key := nullif(trim(coalesce(p_idempotency_key, '')), '');

  if v_idempotency_key is not null then
    select to_jsonb(j)
    into v_existing_job
    from public.club_equipment_maintenance_jobs j
    where j.club_id = v_club_id
      and j.metadata->>'maintenance_idempotency_key' = v_idempotency_key
    order by j.created_at desc
    limit 1;

    if v_existing_job is not null then
      return jsonb_build_object(
        'ok', true,
        'idempotent', true,
        'club_id', v_club_id,
        'maintenance_job', v_existing_job
      );
    end if;
  end if;

  v_quote := public.equipment_quote_maintenance(v_club_id, p_inventory_item_id);

  if coalesce((v_quote->>'can_maintain')::boolean, false) is not true then
    raise exception 'Cannot maintain equipment: %', coalesce(v_quote->>'reason', 'unknown reason');
  end if;

  v_cost_cash := (v_quote->>'maintenance_cost_cash')::bigint;
  v_duration_game_days := (v_quote->>'duration_game_days')::integer;
  v_condition_before := (v_quote->>'condition_percent')::numeric;
  v_condition_after := (v_quote->>'condition_after')::numeric;

  v_current_game_date := public.get_current_game_date_date();
  v_complete_game_date := v_current_game_date + v_duration_game_days;

  select owner_user_id
  into v_owner_user_id
  from public.clubs
  where id = v_club_id;

  perform set_config('finance.internal', '1', true);

  v_finance_tx_id := public.finance_spend_from_club(
    v_club_id,
    v_cost_cash,
    'equipment_maintenance',
    'SINK',
    coalesce(v_idempotency_key, 'equipment_maintenance:' || p_inventory_item_id::text || ':' || gen_random_uuid()::text),
    jsonb_build_object(
      'inventory_item_id', p_inventory_item_id,
      'quote', v_quote,
      'source', 'equipment_start_maintenance'
    )
  );

  insert into public.club_equipment_maintenance_jobs (
    club_id,
    inventory_item_id,
    status,
    condition_before,
    condition_after,
    cost_cash,
    finance_transaction_id,
    started_game_date,
    complete_game_date,
    metadata
  )
  values (
    v_club_id,
    p_inventory_item_id,
    'pending',
    v_condition_before,
    v_condition_after,
    v_cost_cash,
    v_finance_tx_id,
    v_current_game_date,
    v_complete_game_date,
    jsonb_build_object(
      'maintenance_idempotency_key', v_idempotency_key,
      'quote', v_quote,
      'started_at', now(),
      'started_game_date', v_current_game_date,
      'complete_game_date', v_complete_game_date
    )
  )
  returning id
  into v_job_id;

  update public.club_equipment_inventory
  set
    status = 'in_maintenance',
    metadata = metadata || jsonb_build_object(
      'active_maintenance_job_id', v_job_id,
      'maintenance_started_game_date', v_current_game_date,
      'maintenance_complete_game_date', v_complete_game_date,
      'maintenance_finance_transaction_id', v_finance_tx_id
    ),
    updated_at = now()
  where id = p_inventory_item_id
    and club_id = v_club_id;

  if v_owner_user_id is not null then
    perform public.create_infrastructure_notification(
      v_owner_user_id,
      'EQUIPMENT_MAINTENANCE_STARTED',
      'Equipment Maintenance Started',
      coalesce(v_quote->>'display_name', 'Equipment') || ' maintenance started.',
      '#/dashboard/equipment',
      jsonb_build_object(
        'club_id', v_club_id,
        'inventory_item_id', p_inventory_item_id,
        'maintenance_job_id', v_job_id,
        'cost_cash', v_cost_cash,
        'complete_game_date', v_complete_game_date,
        'finance_transaction_id', v_finance_tx_id
      )
    );
  end if;

  return jsonb_build_object(
    'ok', true,
    'club_id', v_club_id,
    'inventory_item_id', p_inventory_item_id,
    'maintenance_job_id', v_job_id,
    'cost_cash', v_cost_cash,
    'finance_transaction_id', v_finance_tx_id,
    'started_game_date', v_current_game_date,
    'complete_game_date', v_complete_game_date,
    'quote', v_quote
  );
end;
$function$;

