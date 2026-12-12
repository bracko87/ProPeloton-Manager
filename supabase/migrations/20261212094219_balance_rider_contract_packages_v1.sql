-- Balance both rider negotiation types and use the exact submitted upfront amounts.
CREATE OR REPLACE FUNCTION public.sign_free_agent_from_negotiation(p_negotiation_id uuid)
 RETURNS TABLE(free_agent_id uuid, rider_id uuid, club_id uuid, contract_id uuid, salary_weekly integer, duration_seasons smallint, starts_on date, expires_on date, start_season_number integer, end_season_number integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$declare
  v_uid uuid;
  v_actor_club_id uuid;
  v_game_date date;

  v_free_agent_id uuid;
  v_rider_id uuid;
  v_club_id uuid;
  v_status text;
  v_offer_salary_weekly integer;
  v_offer_duration_seasons smallint;
  v_min_acceptable_salary_weekly integer;
  v_offered_signing_bonus bigint;
  v_offered_agent_fee bigint;
  v_fa_status text;
  v_available_from date;
  v_expires_market_on date;
  v_source_club_id uuid;
  v_role public.rider_role;
  v_morale smallint;
  v_rider_name text;

  v_start_season_number integer;
  v_end_season_number integer;
  v_contract_expires_on date;
  v_contract_id uuid;

  v_signing_market_value bigint;
  v_signing_bonus bigint := 0;
  v_agent_fee bigint := 0;
  v_min_signing_bonus bigint := 0;
  v_min_agent_fee bigint := 0;
  v_transfer_lock_until_game_date date;
  v_finance_transaction_id uuid;
  v_club_cash_account_id uuid;
  v_sink_account_id uuid;
  v_total_signing_cost bigint := 0;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  v_actor_club_id := public._get_owned_main_club_id(v_uid);
  if v_actor_club_id is null then
    raise exception 'Main club not found';
  end if;

  v_game_date := public.get_current_game_date_date();
  if v_game_date is null then
    raise exception 'Game date is not available';
  end if;

  select
    n.free_agent_id,
    n.rider_id,
    n.club_id,
    n.status,
    n.offer_salary_weekly,
    n.offer_duration_seasons,
    n.min_acceptable_salary_weekly,
    n.offer_signing_bonus,
    n.offer_agent_fee,
    fa.status,
    fa.available_from_game_date,
    fa.expires_on_game_date,
    fa.source_club_id,
    r.role,
    r.morale,
    coalesce(
      nullif(trim(concat_ws(' ', r.first_name, r.last_name)), ''),
      nullif(r.display_name, ''),
      'Unknown rider'
    )
  into
    v_free_agent_id,
    v_rider_id,
    v_club_id,
    v_status,
    v_offer_salary_weekly,
    v_offer_duration_seasons,
    v_min_acceptable_salary_weekly,
    v_offered_signing_bonus,
    v_offered_agent_fee,
    v_fa_status,
    v_available_from,
    v_expires_market_on,
    v_source_club_id,
    v_role,
    v_morale,
    v_rider_name
  from public.rider_free_agent_negotiations n
  join public.rider_free_agents fa
    on fa.id = n.free_agent_id
  join public.riders r
    on r.id = n.rider_id
  where n.id = p_negotiation_id
  for update of n, fa, r;

  if not found then
    raise exception 'Negotiation not found';
  end if;

  if v_club_id <> v_actor_club_id then
    raise exception 'Only the negotiating club owner can sign this rider';
  end if;

  if v_status <> 'open' then
    raise exception 'Negotiation is not open';
  end if;

  if v_fa_status <> 'available' then
    raise exception 'Free agent is not available';
  end if;

  if v_game_date < v_available_from then
    raise exception 'Free agent is not available yet';
  end if;

  if v_game_date > v_expires_market_on then
    raise exception 'Free agent listing has expired';
  end if;

  if v_offer_salary_weekly is null or v_offer_salary_weekly <= 0 then
    raise exception 'Negotiation has no valid salary offer';
  end if;

  if v_offer_duration_seasons is null or v_offer_duration_seasons < 1 then
    raise exception 'Negotiation has no valid duration';
  end if;

  if v_offer_salary_weekly < coalesce(v_min_acceptable_salary_weekly, 0) then
    raise exception 'Offered salary is below the minimum acceptable salary';
  end if;

  if exists (
    select 1
    from public.club_riders cr
    where cr.rider_id = v_rider_id
  ) then
    raise exception 'Rider is already assigned to a club';
  end if;

  if exists (
    select 1
    from public.rider_contracts rc
    where rc.rider_id = v_rider_id
      and rc.status = 'active'
  ) then
    raise exception 'Rider already has an active contract';
  end if;

  perform public.refresh_rider_value_snapshot(v_rider_id);

  select coalesce(r.market_value, 0)
  into v_signing_market_value
  from public.riders r
  where r.id = v_rider_id;

  if coalesce(v_signing_market_value, 0) <= 0 then
    raise exception 'Could not resolve signing market value for free agent';
  end if;

  v_min_signing_bonus := floor(v_signing_market_value::numeric * 0.10)::bigint;
  v_min_agent_fee := floor(v_signing_market_value::numeric * 0.15)::bigint;

  v_signing_bonus := coalesce(v_offered_signing_bonus, v_min_signing_bonus);
  v_agent_fee := coalesce(v_offered_agent_fee, v_min_agent_fee);
  if v_signing_bonus < 0 or v_agent_fee < 0 then raise exception 'Invalid negative signing costs'; end if;
  if not exists (select 1 from public._evaluate_free_agent_offer_package(v_free_agent_id,v_club_id,v_offer_salary_weekly,v_offer_duration_seasons::integer,v_signing_bonus::integer,v_agent_fee::integer) e where e.predicted_outcome='accept') then
    raise exception 'The rider has not accepted this contract package';
  end if;

  v_transfer_lock_until_game_date := v_game_date + 90;

  v_start_season_number := public.season_from_game_date(v_game_date);
  v_end_season_number := v_start_season_number + v_offer_duration_seasons - 1;
  v_contract_expires_on := public.get_game_date_for_season_end(v_end_season_number);

  insert into public.club_riders (
    club_id,
    rider_id,
    assigned_role
  )
  values (
    v_actor_club_id,
    v_rider_id,
    v_role
  );

  insert into public.rider_contracts (
    rider_id,
    club_id,
    salary_weekly,
    signed_at,
    starts_on,
    expires_on,
    duration_seasons,
    status,
    signed_morale,
    notes_json,
    start_season_number,
    end_season_number,
    acquisition_type,
    acquisition_game_date,
    acquisition_market_value,
    acquisition_source_free_agent_id,
    free_agent_signing_bonus,
    free_agent_agent_fee,
    free_agent_transfer_lock_until_game_date
  )
  values (
    v_rider_id,
    v_actor_club_id,
    v_offer_salary_weekly,
    now(),
    v_game_date,
    v_contract_expires_on,
    v_offer_duration_seasons,
    'active',
    v_morale,
    jsonb_build_object(
      'free_agent_signing', jsonb_build_object(
        'free_agent_id', v_free_agent_id,
        'signed_from_negotiation_id', p_negotiation_id,
        'signed_by_user_id', v_uid,
        'signed_on_game_date', v_game_date,
        'acquisition_market_value', v_signing_market_value,
        'signing_bonus', v_signing_bonus,
        'agent_fee', v_agent_fee,
        'transfer_lock_until_game_date', v_transfer_lock_until_game_date
      )
    ),
    v_start_season_number,
    v_end_season_number,
    'free_agent',
    v_game_date,
    v_signing_market_value,
    v_free_agent_id,
    v_signing_bonus,
    v_agent_fee,
    v_transfer_lock_until_game_date
  )
  returning id
  into v_contract_id;

  v_total_signing_cost := coalesce(v_signing_bonus, 0) + coalesce(v_agent_fee, 0);

  if v_total_signing_cost > 0 then
    select a.id
    into v_club_cash_account_id
    from finance.accounts a
    where a.club_id = v_actor_club_id
      and a.kind = 'main'
      and a.currency = 'CASH'
    limit 1;

    if v_club_cash_account_id is null then
      raise exception 'Club cash account not found for free-agent signing';
    end if;

    select a.id
    into v_sink_account_id
    from finance.accounts a
    where a.club_id is null
      and a.system_code = 'SINK'
      and a.kind = 'main'
      and a.currency = 'CASH'
    limit 1;

    if v_sink_account_id is null then
      raise exception 'System SINK account not found for free-agent signing';
    end if;

    select t.id
    into v_finance_transaction_id
    from finance.transactions t
    where t.idempotency_key = 'free-agent-signing:' || p_negotiation_id::text
    limit 1;

    if v_finance_transaction_id is null then
      insert into finance.transactions (
        type,
        created_at,
        created_by,
        idempotency_key,
        metadata
      )
      values (
        'free_agent_signing_cost_paid',
        now(),
        v_uid,
        'free-agent-signing:' || p_negotiation_id::text,
        jsonb_build_object(
          'currency', 'CASH',
          'free_agent_id', v_free_agent_id,
          'negotiation_id', p_negotiation_id,
          'rider_id', v_rider_id,
          'club_id', v_actor_club_id,
          'contract_id', v_contract_id,
          'signing_bonus', v_signing_bonus,
          'agent_fee', v_agent_fee,
          'total_cost', v_total_signing_cost
        )
      )
      returning id
      into v_finance_transaction_id;

      insert into finance.entries (
        transaction_id,
        account_id,
        amount,
        memo
      )
      values
        (v_finance_transaction_id, v_club_cash_account_id, -v_total_signing_cost, 'debit'),
        (v_finance_transaction_id, v_sink_account_id,  v_total_signing_cost, 'credit');
    end if;
  end if;

  update public.rider_free_agents fa
  set status = 'signed'
  where fa.id = v_free_agent_id;

  update public.rider_free_agent_negotiations n
  set
    status = 'completed',
    closed_reason = 'signed',
    locked_until = null,
    notes_json = coalesce(n.notes_json, '{}'::jsonb) || jsonb_build_object(
      'completed_at', now(),
      'signed_on_game_date', v_game_date,
      'contract_id', v_contract_id,
      'salary_weekly', v_offer_salary_weekly,
      'duration_seasons', v_offer_duration_seasons,
      'acquisition_market_value', v_signing_market_value,
      'signing_bonus', v_signing_bonus,
      'agent_fee', v_agent_fee,
      'transfer_lock_until_game_date', v_transfer_lock_until_game_date
    )
  where n.id = p_negotiation_id;

  update public.rider_free_agent_negotiations n
  set
    status = 'withdrawn',
    closed_reason = 'free_agent_signed_elsewhere',
    locked_until = null,
    notes_json = coalesce(n.notes_json, '{}'::jsonb) || jsonb_build_object(
      'withdrawn_at', now(),
      'reason', 'free_agent_signed_elsewhere',
      'winning_negotiation_id', p_negotiation_id
    )
  where n.free_agent_id = v_free_agent_id
    and n.id <> p_negotiation_id
    and n.status = 'open';

  update public.riders r
  set
    release_requested = false,
    asking_price = null,
    asking_price_manual = false,
    asking_price_updated_at = now()
  where r.id = v_rider_id;

  perform public.log_rider_free_agent_event(
    p_event_type      => 'free_agent_signed',
    p_rider_id        => v_rider_id,
    p_free_agent_id   => v_free_agent_id,
    p_negotiation_id  => p_negotiation_id,
    p_source_club_id  => v_source_club_id,
    p_club_id         => v_actor_club_id,
    p_actor_user_id   => v_uid,
    p_event_game_date => v_game_date,
    p_payload         => jsonb_build_object(
      'source', 'user_signing',
      'contract_id', v_contract_id,
      'salary_weekly', v_offer_salary_weekly,
      'duration_seasons', v_offer_duration_seasons,
      'starts_on', v_game_date,
      'expires_on', v_contract_expires_on,
      'start_season_number', v_start_season_number,
      'end_season_number', v_end_season_number,
      'acquisition_market_value', v_signing_market_value,
      'signing_bonus', v_signing_bonus,
      'agent_fee', v_agent_fee,
      'transfer_lock_until_game_date', v_transfer_lock_until_game_date
    )
  );

  perform public.create_infrastructure_notification(
    v_uid,
    'FREE_AGENT_SIGNED',
    'Free agent signed',
    format(
      'You signed %s for %s/week on a %s-season contract.',
      v_rider_name,
      to_char(v_offer_salary_weekly, 'FM999,999,999'),
      v_offer_duration_seasons
    ),
    '/dashboard/my-riders/' || v_rider_id::text,
    jsonb_build_object(
      'free_agent_id', v_free_agent_id,
      'rider_id', v_rider_id,
      'rider_name', v_rider_name,
      'club_id', v_actor_club_id,
      'contract_id', v_contract_id,
      'salary_weekly', v_offer_salary_weekly,
      'duration_seasons', v_offer_duration_seasons,
      'starts_on', v_game_date,
      'expires_on', v_contract_expires_on,
      'start_season_number', v_start_season_number,
      'end_season_number', v_end_season_number,
      'acquisition_market_value', v_signing_market_value,
      'signing_bonus', v_signing_bonus,
      'agent_fee', v_agent_fee,
      'transfer_lock_until_game_date', v_transfer_lock_until_game_date,
      'rider_profile_path', '/dashboard/my-riders/' || v_rider_id::text,
      'free_agents_path', '/dashboard/transfers?market=free_agents'
    )
  );

  return query
  select
    v_free_agent_id,
    v_rider_id,
    v_actor_club_id,
    v_contract_id,
    v_offer_salary_weekly,
    v_offer_duration_seasons,
    v_game_date,
    v_contract_expires_on,
    v_start_season_number,
    v_end_season_number;
end;$function$;

CREATE OR REPLACE FUNCTION public.admin_sign_free_agent_from_negotiation(p_negotiation_id uuid, p_actor_user_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(free_agent_id uuid, rider_id uuid, club_id uuid, contract_id uuid, salary_weekly integer, duration_seasons smallint, starts_on date, expires_on date, start_season_number integer, end_season_number integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$declare
  v_game_date date;
  v_free_agent_id uuid;
  v_rider_id uuid;
  v_club_id uuid;
  v_status text;
  v_offer_salary_weekly integer;
  v_offer_duration_seasons smallint;
  v_min_acceptable_salary_weekly integer;
  v_offered_signing_bonus bigint;
  v_offered_agent_fee bigint;
  v_min_signing_bonus bigint := 0;
  v_min_agent_fee bigint := 0;
  v_fa_status text;
  v_available_from date;
  v_expires_market_on date;
  v_role public.rider_role;
  v_morale smallint;
  v_source_club_id uuid;
  v_start_season_number integer;
  v_end_season_number integer;
  v_contract_expires_on date;
  v_contract_id uuid;

  v_signing_market_value bigint;
  v_signing_bonus bigint := 0;
  v_agent_fee bigint := 0;
  v_transfer_lock_until_game_date date;

  v_signing_cost_tx_id uuid;
  v_club_cash_account_id uuid;
  v_sink_account_id uuid;
  v_total_signing_cost bigint := 0;
begin
  v_game_date := public.get_current_game_date_date();

  if v_game_date is null then
    raise exception 'Game date is not available';
  end if;

  select
    n.free_agent_id,
    n.rider_id,
    n.club_id,
    n.status,
    n.offer_salary_weekly,
    n.offer_duration_seasons,
    n.min_acceptable_salary_weekly,
    n.offer_signing_bonus,
    n.offer_agent_fee,
    fa.status,
    fa.available_from_game_date,
    fa.expires_on_game_date,
    fa.source_club_id,
    r.role,
    r.morale
  into
    v_free_agent_id,
    v_rider_id,
    v_club_id,
    v_status,
    v_offer_salary_weekly,
    v_offer_duration_seasons,
    v_min_acceptable_salary_weekly,
    v_offered_signing_bonus,
    v_offered_agent_fee,
    v_fa_status,
    v_available_from,
    v_expires_market_on,
    v_source_club_id,
    v_role,
    v_morale
  from public.rider_free_agent_negotiations n
  join public.rider_free_agents fa on fa.id = n.free_agent_id
  join public.riders r on r.id = n.rider_id
  where n.id = p_negotiation_id
  for update of n, fa, r;

  if not found then
    raise exception 'Negotiation not found';
  end if;

  if v_status <> 'open' then
    raise exception 'Negotiation is not open';
  end if;

  if v_fa_status <> 'available' then
    raise exception 'Free agent is not available';
  end if;

  if v_game_date < v_available_from then
    raise exception 'Free agent is not available yet';
  end if;

  if v_game_date > v_expires_market_on then
    raise exception 'Free agent listing has expired';
  end if;

  if v_offer_salary_weekly is null or v_offer_salary_weekly <= 0 then
    raise exception 'Negotiation has no valid salary offer';
  end if;

  if v_offer_duration_seasons is null or v_offer_duration_seasons < 1 then
    raise exception 'Negotiation has no valid duration';
  end if;

  if v_offer_salary_weekly < coalesce(v_min_acceptable_salary_weekly, 0) then
    raise exception 'Offered salary is below the minimum acceptable salary';
  end if;

  if exists (
    select 1
    from public.club_riders cr
    where cr.rider_id = v_rider_id
  ) then
    raise exception 'Rider is already assigned to a club';
  end if;

  if exists (
    select 1
    from public.rider_contracts rc
    where rc.rider_id = v_rider_id
      and rc.status = 'active'
  ) then
    raise exception 'Rider already has an active contract';
  end if;

  perform public.refresh_rider_value_snapshot(v_rider_id);

  select coalesce(r.market_value, 0)
  into v_signing_market_value
  from public.riders r
  where r.id = v_rider_id;

  if coalesce(v_signing_market_value, 0) <= 0 then
    raise exception 'Could not resolve signing market value for free agent';
  end if;

  v_min_signing_bonus := floor(v_signing_market_value::numeric * 0.10)::bigint;
  v_min_agent_fee := floor(v_signing_market_value::numeric * 0.15)::bigint;

  v_signing_bonus := coalesce(v_offered_signing_bonus, v_min_signing_bonus);
  v_agent_fee := coalesce(v_offered_agent_fee, v_min_agent_fee);
  if v_signing_bonus < 0 or v_agent_fee < 0 then raise exception 'Invalid negative signing costs'; end if;

  v_transfer_lock_until_game_date := v_game_date + 90;

  v_start_season_number := public.season_from_game_date(v_game_date);
  v_end_season_number := v_start_season_number + v_offer_duration_seasons - 1;
  v_contract_expires_on := public.get_game_date_for_season_end(v_end_season_number);

  insert into public.club_riders (
    club_id,
    rider_id,
    assigned_role
  )
  values (
    v_club_id,
    v_rider_id,
    v_role
  );

  insert into public.rider_contracts (
    rider_id,
    club_id,
    salary_weekly,
    signed_at,
    starts_on,
    expires_on,
    duration_seasons,
    status,
    signed_morale,
    notes_json,
    start_season_number,
    end_season_number,
    acquisition_type,
    acquisition_game_date,
    acquisition_market_value,
    acquisition_source_free_agent_id,
    free_agent_signing_bonus,
    free_agent_agent_fee,
    free_agent_transfer_lock_until_game_date
  )
  values (
    v_rider_id,
    v_club_id,
    v_offer_salary_weekly,
    now(),
    v_game_date,
    v_contract_expires_on,
    v_offer_duration_seasons,
    'active',
    v_morale,
    jsonb_build_object(
      'free_agent_signing', jsonb_build_object(
        'free_agent_id', v_free_agent_id,
        'signed_from_negotiation_id', p_negotiation_id,
        'signed_by_user_id', p_actor_user_id,
        'signed_on_game_date', v_game_date,
        'acquisition_market_value', v_signing_market_value,
        'signing_bonus', v_signing_bonus,
        'agent_fee', v_agent_fee,
        'transfer_lock_until_game_date', v_transfer_lock_until_game_date,
        'source', 'admin_helper'
      )
    ),
    v_start_season_number,
    v_end_season_number,
    'free_agent',
    v_game_date,
    v_signing_market_value,
    v_free_agent_id,
    v_signing_bonus,
    v_agent_fee,
    v_transfer_lock_until_game_date
  )
  returning id into v_contract_id;

  v_total_signing_cost := coalesce(v_signing_bonus, 0) + coalesce(v_agent_fee, 0);

  if v_total_signing_cost > 0 then
    select a.id
    into v_club_cash_account_id
    from finance.accounts a
    where a.club_id = v_club_id
      and a.currency = 'CASH'
      and a.kind = 'main'
    limit 1
    for update;

    if v_club_cash_account_id is null then
      raise exception 'Club cash account not found';
    end if;

    select a.id
    into v_sink_account_id
    from finance.accounts a
    where a.system_code = 'SINK'
      and a.currency = 'CASH'
      and a.kind = 'main'
    limit 1
    for update;

    if v_sink_account_id is null then
      raise exception 'Sink cash account not found';
    end if;

    -- free-agent signing cost transaction
    select t.id
    into v_signing_cost_tx_id
    from finance.transactions t
    where t.idempotency_key = format('free-agent-signing-cost:%s', p_negotiation_id)
    limit 1;

    if v_signing_cost_tx_id is null and coalesce(v_total_signing_cost, 0) > 0 then
      insert into finance.transactions (
        id,
        type,
        created_at,
        created_by,
        idempotency_key,
        metadata
      )
      values (
        gen_random_uuid(),
        'rider_free_agent_signing_cost_paid',
        now(),
        p_actor_user_id,
        format('free-agent-signing-cost:%s', p_negotiation_id),
        jsonb_build_object(
          'source', 'admin_helper',
          'free_agent_id', v_free_agent_id,
          'rider_id', v_rider_id,
          'negotiation_id', p_negotiation_id,
          'contract_id', v_contract_id,
          'club_id', v_club_id,
          'signing_bonus', coalesce(v_signing_bonus, 0),
          'agent_fee', coalesce(v_agent_fee, 0),
          'total_signing_cost', coalesce(v_total_signing_cost, 0),
          'currency', 'CASH'
        )
      )
      returning id into v_signing_cost_tx_id;
    end if;

    insert into finance.entries (
      transaction_id,
      account_id,
      amount,
      memo,
      created_at
    )
    values
      (
        v_signing_cost_tx_id,
        v_club_cash_account_id,
        -v_total_signing_cost,
        'debit',
        now()
      ),
      (
        v_signing_cost_tx_id,
        v_sink_account_id,
        v_total_signing_cost,
        'credit',
        now()
      );

    update finance.account_balances
    set
      balance = balance - v_total_signing_cost,
      updated_at = now()
    where account_id = v_club_cash_account_id;

    update finance.account_balances
    set
      balance = balance + v_total_signing_cost,
      updated_at = now()
    where account_id = v_sink_account_id;
  end if;

  update public.rider_free_agents fa
  set status = 'signed'
  where fa.id = v_free_agent_id;

  update public.rider_free_agent_negotiations n
  set
    status = 'completed',
    closed_reason = 'signed',
    locked_until = null,
    notes_json = coalesce(n.notes_json, '{}'::jsonb) || jsonb_build_object(
      'completed_at', now(),
      'signed_on_game_date', v_game_date,
      'contract_id', v_contract_id,
      'salary_weekly', v_offer_salary_weekly,
      'duration_seasons', v_offer_duration_seasons,
      'acquisition_market_value', v_signing_market_value,
      'signing_bonus', v_signing_bonus,
      'agent_fee', v_agent_fee,
      'transfer_lock_until_game_date', v_transfer_lock_until_game_date,
      'finance_transaction_id', v_signing_cost_tx_id,
      'total_signing_cost', v_total_signing_cost
    )
  where n.id = p_negotiation_id;

  update public.rider_free_agent_negotiations n
  set
    status = 'withdrawn',
    closed_reason = 'free_agent_signed_elsewhere',
    locked_until = null,
    notes_json = coalesce(n.notes_json, '{}'::jsonb) || jsonb_build_object(
      'withdrawn_at', now(),
      'reason', 'free_agent_signed_elsewhere',
      'winning_negotiation_id', p_negotiation_id
    )
  where n.free_agent_id = v_free_agent_id
    and n.id <> p_negotiation_id
    and n.status = 'open';

  update public.riders r
  set
    release_requested = false,
    asking_price = null,
    asking_price_manual = false,
    asking_price_updated_at = now()
  where r.id = v_rider_id;

  perform public.log_rider_free_agent_event(
    p_event_type      => 'free_agent_signed',
    p_rider_id        => v_rider_id,
    p_free_agent_id   => v_free_agent_id,
    p_negotiation_id  => p_negotiation_id,
    p_source_club_id  => v_source_club_id,
    p_club_id         => v_club_id,
    p_actor_user_id   => p_actor_user_id,
    p_event_game_date => v_game_date,
    p_payload         => jsonb_build_object(
      'source', 'admin_helper',
      'contract_id', v_contract_id,
      'salary_weekly', v_offer_salary_weekly,
      'duration_seasons', v_offer_duration_seasons,
      'starts_on', v_game_date,
      'expires_on', v_contract_expires_on,
      'start_season_number', v_start_season_number,
      'end_season_number', v_end_season_number,
      'acquisition_market_value', v_signing_market_value,
      'signing_bonus', v_signing_bonus,
      'agent_fee', v_agent_fee,
      'transfer_lock_until_game_date', v_transfer_lock_until_game_date,
      'finance_transaction_id', v_signing_cost_tx_id,
      'total_signing_cost', v_total_signing_cost
    )
  );

  return query
  select
    v_free_agent_id,
    v_rider_id,
    v_club_id,
    v_contract_id,
    v_offer_salary_weekly,
    v_offer_duration_seasons,
    v_game_date,
    v_contract_expires_on,
    v_start_season_number,
    v_end_season_number;
end;$function$;

CREATE OR REPLACE FUNCTION public.submit_free_agent_offer(p_negotiation_id uuid, p_offer_salary_weekly integer, p_offer_duration_seasons integer, p_offer_signing_bonus integer, p_offer_agent_fee integer)
 RETURNS TABLE(negotiation_id uuid, status text, message text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_negotiation public.rider_free_agent_negotiations%rowtype;
  v_game_date date;

  v_market_value integer := 0;
  v_min_signing_bonus integer := 0;
  v_min_agent_fee integer := 0;
  v_preferred_duration integer := 1;
  v_next_attempt_count integer := 0;

  v_eval record;

  v_new_status text;
  v_closed_reason text := null;
  v_locked_until timestamptz := null;
  v_message text := '';
begin
  if p_negotiation_id is null then
    raise exception 'Negotiation id is required';
  end if;

  if p_offer_salary_weekly is null or p_offer_salary_weekly <= 0 then
    raise exception 'Weekly salary must be greater than 0';
  end if;

  if p_offer_duration_seasons is null or p_offer_duration_seasons <= 0 then
    raise exception 'Contract duration must be at least 1 season';
  end if;

  if p_offer_duration_seasons > 5 then
    raise exception 'Contract duration cannot exceed 5 seasons';
  end if;

  if p_offer_signing_bonus is null or p_offer_signing_bonus < 0 then
    raise exception 'Signing bonus must be 0 or greater';
  end if;

  if p_offer_agent_fee is null or p_offer_agent_fee < 0 then
    raise exception 'Agent fee must be 0 or greater';
  end if;

  select n.*
  into v_negotiation
  from public.rider_free_agent_negotiations n
  where n.id = p_negotiation_id
  for update;

  if not found then
    raise exception 'Negotiation not found';
  end if;

  if lower(coalesce(v_negotiation.status, '')) in (
    'accepted',
    'declined',
    'rejected',
    'expired',
    'completed',
    'withdrawn'
  ) then
    return query
    select
      v_negotiation.id,
      coalesce(v_negotiation.status, 'closed'),
      'This negotiation is already closed.';
    return;
  end if;

  v_game_date := public.get_current_game_date_date();
  if v_game_date is null then
    raise exception 'Game date is not available';
  end if;

  if v_negotiation.expires_on_game_date is not null
     and v_negotiation.expires_on_game_date < v_game_date then
    update public.rider_free_agent_negotiations
    set
      status = 'expired',
      closed_reason = 'negotiation_expired',
      updated_at = now()
    where id = v_negotiation.id;

    return query
    select
      v_negotiation.id,
      'expired',
      'Negotiation expired before agreement was reached.';
    return;
  end if;

  select coalesce(round(r.market_value)::integer, 0)
  into v_market_value
  from public.riders r
  where r.id = v_negotiation.rider_id;

  v_min_signing_bonus := floor(greatest(v_market_value, 0) * 0.10);
  v_min_agent_fee := floor(greatest(v_market_value, 0) * 0.15);
  v_preferred_duration := greatest(coalesce(v_negotiation.preferred_duration_seasons, 1), 1);

  -- The market-based amounts are negotiation targets, not mandatory minimums.


  v_next_attempt_count := coalesce(v_negotiation.attempt_count, 0) + 1;

  update public.rider_free_agent_negotiations
  set
    offer_salary_weekly = p_offer_salary_weekly,
    offer_duration_seasons = p_offer_duration_seasons,
    offer_signing_bonus = p_offer_signing_bonus,
    offer_agent_fee = p_offer_agent_fee,
    attempt_count = v_next_attempt_count,
    updated_at = now()
  where id = v_negotiation.id;

  select *
  into v_eval
  from public._evaluate_free_agent_offer_package(
    v_negotiation.free_agent_id,
    v_negotiation.club_id,
    p_offer_salary_weekly,
    p_offer_duration_seasons,
    p_offer_signing_bonus,
    p_offer_agent_fee
  )
  limit 1;

  if p_offer_salary_weekly < coalesce(v_negotiation.min_acceptable_salary_weekly, 0) then
    v_new_status := 'countered';
    v_closed_reason := 'salary_too_low';
    v_locked_until := now() + interval '12 hours';
    v_message := 'The rider wants a higher weekly salary.';
  elsif p_offer_duration_seasons < greatest(v_preferred_duration - 1, 1) then
    v_new_status := 'countered';
    v_closed_reason := 'contract_too_short';
    v_locked_until := now() + interval '12 hours';
    v_message := 'The rider wants a longer contract.';
  elsif p_offer_duration_seasons > v_preferred_duration + 2 then
    v_new_status := 'countered';
    v_closed_reason := 'contract_too_long';
    v_locked_until := now() + interval '12 hours';
    v_message := 'The rider is not comfortable with such a long contract.';
  elsif coalesce(v_eval.predicted_outcome, 'counter') = 'accept' then
    v_new_status := 'open';
    v_closed_reason := null;
    v_locked_until := null;
    v_message := 'This package looks acceptable. Signing can proceed.';
  elsif coalesce(v_negotiation.max_attempts, 0) > 0
        and v_next_attempt_count >= v_negotiation.max_attempts
        and coalesce(v_eval.predicted_outcome, 'counter') = 'decline' then
    v_new_status := 'declined';
    v_closed_reason := coalesce(v_eval.primary_reason, 'salary_or_duration_not_competitive');
    v_locked_until := null;
    v_message := 'The rider has ended the negotiation.';
  else
    v_new_status := 'countered';
    v_closed_reason := coalesce(v_eval.primary_reason, 'salary_or_duration_not_competitive');
    v_locked_until := now() + interval '12 hours';
    v_message := coalesce(v_eval.summary_text, 'The rider wants a stronger overall package.');
  end if;

  update public.rider_free_agent_negotiations
  set
    status = v_new_status,
    closed_reason = v_closed_reason,
    locked_until = v_locked_until,
    notes_json = coalesce(notes_json, '{}'::jsonb) || jsonb_build_object(
      'last_preview_total_score', v_eval.total_score,
      'last_preview_acceptance_percent', v_eval.acceptance_percent,
      'last_preview_acceptance_band', v_eval.acceptance_band,
      'last_preview_predicted_outcome', v_eval.predicted_outcome,
      'last_preview_primary_reason', v_eval.primary_reason,
      'last_preview_reasons', v_eval.reasons,
      'last_preview_hard_block', v_eval.hard_block
    ),
    updated_at = now()
  where id = v_negotiation.id;

  return query
  select
    v_negotiation.id,
    v_new_status,
    v_message;
end;
$function$;

CREATE OR REPLACE FUNCTION public._evaluate_free_agent_offer_package(p_free_agent_id uuid, p_club_id uuid, p_offer_salary_weekly integer, p_offer_duration_seasons integer, p_offer_signing_bonus integer, p_offer_agent_fee integer)
 RETURNS TABLE(total_score integer, acceptance_percent integer, acceptance_band text, predicted_outcome text, summary_text text, primary_reason text, salary_score integer, duration_score integer, bonus_score integer, fee_score integer, tier_score integer, tier_gap integer, desired_tier text, club_tier text, hard_block boolean, reasons jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rider_id uuid;
  v_expected_salary integer := 0;
  v_min_acceptable_salary integer := 0;
  v_preferred_duration smallint := 1;
  v_market_value integer := 0;
  v_desired_tier text := 'amateur';
  v_club_tier text := 'amateur';
  v_age integer := 30;

  v_desired_rank integer := 1;
  v_club_rank integer := 1;
  v_tier_gap integer := 0;

  v_salary_anchor integer := 1;
  v_min_signing_bonus integer := 0;
  v_min_agent_fee integer := 0;

  v_overall_value integer := 50;
  v_potential_value integer := 50;
  v_experience_value integer := 0;

  v_profile_modifier integer := 0;
  v_veteran_relief integer := 0;
  v_elite_lower_tier_block boolean := false;

  v_salary_score integer := 0;
  v_duration_score integer := 0;
  v_bonus_score integer := 0;
  v_fee_score integer := 0;
  v_tier_score integer := 0;
  v_total_score integer := 0;
  v_raw_score numeric := 0;

  v_acceptance_percent integer := 0;
  v_acceptance_band text := 'very_low';
  v_predicted_outcome text := 'decline';
  v_summary_text text := '';
  v_primary_reason text := '';
  v_hard_block boolean := false;
  v_reasons jsonb := '[]'::jsonb;
begin
  if p_free_agent_id is null then
    raise exception 'Free agent id is required';
  end if;

  if p_club_id is null then
    raise exception 'Club id is required';
  end if;

  if p_offer_salary_weekly is null or p_offer_salary_weekly <= 0 then
    raise exception 'Offer salary must be greater than 0';
  end if;

  if p_offer_duration_seasons is null or p_offer_duration_seasons < 1 then
    raise exception 'Offer duration must be at least 1 season';
  end if;

  if p_offer_signing_bonus is null or p_offer_signing_bonus < 0 then
    raise exception 'Signing bonus must be 0 or greater';
  end if;

  if p_offer_agent_fee is null or p_offer_agent_fee < 0 then
    raise exception 'Agent fee must be 0 or greater';
  end if;

  select
    fa.rider_id,
    coalesce(fa.expected_salary_weekly, 0),
    coalesce(fa.min_acceptable_salary_weekly, 0),
    greatest(coalesce(fa.preferred_duration_seasons, 1), 1),
    coalesce(fa.desired_tier, 'amateur'),
    coalesce(round(r.market_value)::integer, 0),
    coalesce(public.get_age_years_on_game_date(r.birth_date), 30),
    coalesce(r.overall, 50),
    coalesce(r.potential, 50)
  into
    v_rider_id,
    v_expected_salary,
    v_min_acceptable_salary,
    v_preferred_duration,
    v_desired_tier,
    v_market_value,
    v_age,
    v_overall_value,
    v_potential_value
  from public.rider_free_agents fa
  join public.riders r
    on r.id = fa.rider_id
  where fa.id = p_free_agent_id
  limit 1;

  v_experience_value := greatest(0, least(100, ((v_age - 18) * 4)));

  if v_rider_id is null then
    raise exception 'Free agent not found';
  end if;

  select coalesce(c.club_tier::text, 'amateur')
  into v_club_tier
  from public.clubs c
  where c.id = p_club_id
  limit 1;

  if v_club_tier is null then
    raise exception 'Club not found';
  end if;

  v_desired_rank :=
    case lower(coalesce(v_desired_tier, 'amateur'))
      when 'worldteam' then 4
      when 'proteam' then 3
      when 'continental' then 2
      else 1
    end;

  v_club_rank :=
    case lower(coalesce(v_club_tier, 'amateur'))
      when 'worldteam' then 4
      when 'proteam' then 3
      when 'continental' then 2
      else 1
    end;

  v_tier_gap := v_desired_rank - v_club_rank;

  v_salary_anchor := greatest(v_expected_salary, v_min_acceptable_salary, 1);
  v_min_signing_bonus := floor(greatest(v_market_value, 0) * 0.10);
  v_min_agent_fee := floor(greatest(v_market_value, 0) * 0.15);

  -- Smooth salary score. A small weekly increase cannot erase a large upfront shortfall.
  -- At the salary anchor, one extra 1% of weekly pay contributes 0.45 points.
  v_salary_score := round(greatest(0::numeric, least(88::numeric,
    50 + 45 * (p_offer_salary_weekly::numeric / v_salary_anchor - 1))))::integer;

  v_duration_score := case
    when p_offer_duration_seasons = v_preferred_duration then 18
    when abs(p_offer_duration_seasons - v_preferred_duration) = 1 then 12
    when abs(p_offer_duration_seasons - v_preferred_duration) = 2 then 6
    else 0
  end;

  -- Independent negotiable upfront components, with diminishing returns.
  -- At the reference amount they contribute 12 and 9 points respectively;
  -- zero contributes zero, not the same score as the reference amount.
  v_bonus_score := round(24::numeric * p_offer_signing_bonus /
    (greatest(v_min_signing_bonus, 1)::numeric + p_offer_signing_bonus))::integer;
  v_fee_score := round(18::numeric * p_offer_agent_fee /
    (greatest(v_min_agent_fee, 1)::numeric + p_offer_agent_fee))::integer;

  v_tier_score := case
    when v_tier_gap <= 0 then 10
    when v_tier_gap = 1 then -18
    when v_tier_gap = 2 then -34
    else -52
  end;

  if v_tier_gap > 0 then
    if v_overall_value >= 78 then
      v_profile_modifier := v_profile_modifier - 18;
      v_reasons := v_reasons || jsonb_build_array(
        'This rider is too strong for the current club tier unless the package is exceptional.'
      );
    elsif v_overall_value >= 72 then
      v_profile_modifier := v_profile_modifier - 12;
      v_reasons := v_reasons || jsonb_build_array(
        'The rider''s overall level makes lower-tier signing difficult.'
      );
    elsif v_overall_value >= 66 then
      v_profile_modifier := v_profile_modifier - 6;
    end if;

    if v_age <= 25 and v_potential_value >= 75 then
      v_profile_modifier := v_profile_modifier - 16;
      v_reasons := v_reasons || jsonb_build_array(
        'Young high-potential riders strongly prefer bigger competitive steps.'
      );
    elsif v_age <= 29 and v_potential_value >= 70 then
      v_profile_modifier := v_profile_modifier - 10;
      v_reasons := v_reasons || jsonb_build_array(
        'The rider still has strong upside, which makes lower-tier signing harder.'
      );
    elsif v_age <= 32 and v_potential_value >= 65 then
      v_profile_modifier := v_profile_modifier - 5;
    end if;

    if v_age between 27 and 32 and v_overall_value >= 70 then
      v_profile_modifier := v_profile_modifier - 8;
      v_reasons := v_reasons || jsonb_build_array(
        'Prime-age established riders are difficult to attract below their competitive level.'
      );
    end if;

    if v_age >= 33 and v_overall_value >= 70 then
      if p_offer_salary_weekly >= ceil(v_expected_salary * 1.08)
         and p_offer_signing_bonus >= ceil(v_min_signing_bonus * 1.10)
         and p_offer_agent_fee >= ceil(v_min_agent_fee * 1.10) then
        v_veteran_relief := 8;
        v_reasons := v_reasons || jsonb_build_array(
          'The rider is older, so a strong money package helps more than it would for a younger rider.'
        );
      else
        v_profile_modifier := v_profile_modifier - 4;
        v_reasons := v_reasons || jsonb_build_array(
          'The rider is older, but still expects a strong financial reason to drop tier.'
        );
      end if;
    end if;

    if v_tier_gap >= 2 and (
      (v_age <= 30 and v_overall_value >= 74)
      or (v_age <= 27 and v_potential_value >= 76)
    ) then
      v_elite_lower_tier_block := true;
      v_hard_block := true;
      v_profile_modifier := v_profile_modifier - 12;
      v_reasons := v_reasons || jsonb_build_array(
        'This is an elite lower-tier target. Signing is extremely difficult without an exceptional offer.'
      );
    end if;
  end if;

  if v_tier_gap > 0 then
    v_reasons := v_reasons || jsonb_build_array(
      'Club tier is below the rider''s preferred level.'
    );
  end if;

  if p_offer_salary_weekly < v_min_acceptable_salary then
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary is below the rider''s minimum.'
    );
  elsif p_offer_salary_weekly < v_expected_salary then
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary is above minimum, but still below expectation.'
    );
  else
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary meets or exceeds the rider''s expectation.'
    );
  end if;

  if p_offer_duration_seasons = v_preferred_duration then
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration matches the rider''s preference.'
    );
  elsif p_offer_duration_seasons < v_preferred_duration then
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration is shorter than the rider prefers.'
    );
  else
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration is longer than the rider prefers.'
    );
  end if;

  if p_offer_signing_bonus > 0 then
    v_reasons := v_reasons || jsonb_build_array('Signing bonus is helping the package.');
  end if;
  if p_offer_agent_fee > 0 then
    v_reasons := v_reasons || jsonb_build_array('Agent fee is helping the package.');
  end if;

  -- Compress exceptionally strong offers gradually, instead of flattening them at 100.
  v_raw_score := v_salary_score +
      v_duration_score +
      v_bonus_score +
      v_fee_score +
      v_tier_score +
      v_profile_modifier + v_veteran_relief + public.team_policy_contract_happiness_bonus_v1(p_club_id);
  v_total_score := round(greatest(0::numeric, case
    when v_raw_score <= 90 then v_raw_score
    else 90 + 10 * (v_raw_score - 90) / (20 + v_raw_score - 90)
  end))::integer;

  v_acceptance_percent := greatest(2, least(95, v_total_score - 8));
  if p_offer_salary_weekly < v_min_acceptable_salary then
    v_acceptance_percent := greatest(2, round(v_acceptance_percent * 0.40)::integer);
  end if;

  v_acceptance_band := case
    when v_acceptance_percent < 20 then 'very_low'
    when v_acceptance_percent < 40 then 'low'
    when v_acceptance_percent < 60 then 'moderate'
    when v_acceptance_percent < 80 then 'high'
    else 'very_high'
  end;

  if p_offer_salary_weekly < v_min_acceptable_salary then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'salary_too_low';
    v_summary_text := 'The package is unlikely to be accepted because salary is below the rider''s minimum.';
  elsif p_offer_duration_seasons < greatest(v_preferred_duration - 1, 1) then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'contract_too_short';
    v_summary_text := 'The rider is likely to push back because the contract is too short.';
  elsif p_offer_duration_seasons > v_preferred_duration + 2 then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'contract_too_long';
    v_summary_text := 'The rider is likely to push back because the contract is too long.';
  elsif v_elite_lower_tier_block
    and (
      v_total_score < 92
      or p_offer_salary_weekly < ceil(v_expected_salary * 1.15)
      or p_offer_signing_bonus < ceil(v_min_signing_bonus * 1.20)
      or p_offer_agent_fee < ceil(v_min_agent_fee * 1.20)
    ) then
    v_predicted_outcome := 'decline';
    v_primary_reason := 'club_tier_too_low';
    v_summary_text := 'This rider is far above the club''s current level. Even a strong offer may not be enough.';
  elsif v_tier_gap > 0
    and (
      v_total_score < 84
      or p_offer_salary_weekly < ceil(v_expected_salary * 1.08)
    ) then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'club_tier_too_low';
    v_summary_text := 'The offer is respectable, but the club tier fit is still working against you.';
  elsif v_total_score >= 84 then
    v_predicted_outcome := 'accept';
    v_primary_reason := 'strong_package';
    v_summary_text := 'This package looks strong and has a good chance of being accepted.';
  elsif v_total_score >= 58 then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'package_not_strong_enough';
    v_summary_text := 'The rider will probably continue negotiating, but the package still needs improvement.';
  else
    v_predicted_outcome := 'decline';
    v_primary_reason := 'weak_package';
    v_summary_text := 'This package looks too weak and is likely to be rejected or heavily countered.';
  end if;

  return query
  select
    v_total_score,
    v_acceptance_percent,
    v_acceptance_band,
    v_predicted_outcome,
    v_summary_text,
    v_primary_reason,
    v_salary_score,
    v_duration_score,
    v_bonus_score,
    v_fee_score,
    v_tier_score,
    v_tier_gap,
    v_desired_tier,
    v_club_tier,
    v_hard_block,
    v_reasons;
end;
$function$;

CREATE OR REPLACE FUNCTION public._evaluate_rider_transfer_offer_package(p_negotiation_id uuid, p_offer_salary_weekly integer, p_offer_duration_seasons integer, p_offer_signing_bonus integer, p_offer_agent_fee integer)
 RETURNS TABLE(total_score integer, acceptance_percent integer, acceptance_band text, predicted_outcome text, summary_text text, primary_reason text, salary_score integer, duration_score integer, bonus_score integer, fee_score integer, tier_score integer, tier_gap integer, desired_tier text, club_tier text, hard_block boolean, reasons jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$declare
  v_rider_id uuid;
  v_buyer_club_id uuid;
  v_seller_club_id uuid;

  v_current_salary integer := 0;
  v_expected_salary integer := 0;
  v_min_acceptable_salary integer := 0;
  v_preferred_duration smallint := 1;
  v_market_value integer := 0;
  v_age integer := 30;
  v_overall_value integer := 50;
  v_potential_value integer := 50;

  v_desired_tier text := 'amateur';
  v_club_tier text := 'amateur';

  v_desired_rank integer := 1;
  v_club_rank integer := 1;
  v_tier_gap integer := 0;

  v_salary_anchor integer := 1;
  v_bonus_anchor integer := 0;
  v_fee_anchor integer := 0;

  v_profile_modifier integer := 0;
  v_veteran_relief integer := 0;
  v_elite_lower_tier_block boolean := false;

  v_salary_score integer := 0;
  v_duration_score integer := 0;
  v_bonus_score integer := 0;
  v_fee_score integer := 0;
  v_tier_score integer := 0;
  v_total_score integer := 0;
  v_raw_score numeric := 0;

  v_acceptance_percent integer := 0;
  v_acceptance_band text := 'very_low';
  v_predicted_outcome text := 'decline';
  v_summary_text text := '';
  v_primary_reason text := '';
  v_hard_block boolean := false;
  v_reasons jsonb := '[]'::jsonb;
begin
  if p_negotiation_id is null then
    raise exception 'Negotiation id is required';
  end if;

  if p_offer_salary_weekly is null or p_offer_salary_weekly <= 0 then
    raise exception 'Offer salary must be greater than 0';
  end if;

  if p_offer_duration_seasons is null or p_offer_duration_seasons < 1 then
    raise exception 'Offer duration must be at least 1 season';
  end if;

  if p_offer_signing_bonus is null or p_offer_signing_bonus < 0 then
    raise exception 'Signing bonus must be 0 or greater';
  end if;

  if p_offer_agent_fee is null or p_offer_agent_fee < 0 then
    raise exception 'Agent fee must be 0 or greater';
  end if;

  select
    n.rider_id,
    n.buyer_club_id,
    n.seller_club_id,
    coalesce(n.current_salary_weekly, 0),
    coalesce(n.expected_salary_weekly, 0),
    coalesce(n.min_acceptable_salary_weekly, 0),
    greatest(coalesce(n.preferred_duration_seasons, 1), 1),
    coalesce(round(r.market_value)::integer, 0),
    coalesce(public.get_age_years_on_game_date(r.birth_date), 30),
    coalesce(r.overall, 50),
    coalesce(r.potential, 50),
    coalesce(bc.club_tier::text, 'amateur'),
    coalesce(sc.club_tier::text, '')
  into
    v_rider_id,
    v_buyer_club_id,
    v_seller_club_id,
    v_current_salary,
    v_expected_salary,
    v_min_acceptable_salary,
    v_preferred_duration,
    v_market_value,
    v_age,
    v_overall_value,
    v_potential_value,
    v_club_tier,
    v_desired_tier
  from public.rider_transfer_negotiations n
  join public.riders r
    on r.id = n.rider_id
  left join public.clubs bc
    on bc.id = n.buyer_club_id
  left join public.clubs sc
    on sc.id = n.seller_club_id
  where n.id = p_negotiation_id
  limit 1;

  if v_rider_id is null then
    raise exception 'Transfer negotiation not found';
  end if;

  if coalesce(v_desired_tier, '') = '' then
    v_desired_tier :=
      case
        when v_overall_value >= 78 then 'worldteam'
        when v_overall_value >= 68 then 'proteam'
        when v_overall_value >= 58 then 'continental'
        else 'amateur'
      end;
  end if;

  v_desired_rank :=
    case lower(coalesce(v_desired_tier, 'amateur'))
      when 'worldteam' then 4
      when 'proteam' then 3
      when 'continental' then 2
      else 1
    end;

  v_club_rank :=
    case lower(coalesce(v_club_tier, 'amateur'))
      when 'worldteam' then 4
      when 'proteam' then 3
      when 'continental' then 2
      else 1
    end;

  v_tier_gap := v_desired_rank - v_club_rank;

  v_salary_anchor := greatest(
    v_current_salary,
    v_expected_salary,
    v_min_acceptable_salary,
    1
  );

  /*
    Transfer negotiations:
    - signing bonus / agent fee are optional
    - no minimum
    - they contribute independently alongside salary + club fit
  */
  v_bonus_anchor := greatest(500, floor(greatest(v_market_value, 0) * 0.03));
  v_fee_anchor := greatest(500, floor(greatest(v_market_value, 0) * 0.04));

  -- Smooth salary score. A small weekly increase cannot erase a large upfront shortfall.
  -- At the salary anchor, one extra 1% of weekly pay contributes 0.45 points.
  v_salary_score := round(greatest(0::numeric, least(88::numeric,
    50 + 45 * (p_offer_salary_weekly::numeric / v_salary_anchor - 1))))::integer;

  v_duration_score := case
    when p_offer_duration_seasons = v_preferred_duration then 18
    when abs(p_offer_duration_seasons - v_preferred_duration) = 1 then 12
    when abs(p_offer_duration_seasons - v_preferred_duration) = 2 then 6
    else 0
  end;

  -- Independent negotiable upfront components, with diminishing returns.
  -- At the reference amount they contribute 12 and 9 points respectively;
  -- zero contributes zero, not the same score as the reference amount.
  v_bonus_score := round(24::numeric * p_offer_signing_bonus /
    (greatest(v_bonus_anchor, 1)::numeric + p_offer_signing_bonus))::integer;
  v_fee_score := round(18::numeric * p_offer_agent_fee /
    (greatest(v_fee_anchor, 1)::numeric + p_offer_agent_fee))::integer;

  v_tier_score := case
    when v_tier_gap <= 0 then 6
    when v_tier_gap = 1 then -18
    when v_tier_gap = 2 then -34
    else -52
  end;

  if v_tier_gap > 0 then
    if v_overall_value >= 78 then
      v_profile_modifier := v_profile_modifier - 18;
      v_reasons := v_reasons || jsonb_build_array(
        'This rider is too strong for the current club tier unless the package is exceptional.'
      );
    elsif v_overall_value >= 72 then
      v_profile_modifier := v_profile_modifier - 12;
      v_reasons := v_reasons || jsonb_build_array(
        'The rider''s overall level makes this lower-tier move difficult.'
      );
    elsif v_overall_value >= 66 then
      v_profile_modifier := v_profile_modifier - 6;
    end if;

    if v_age <= 25 and v_potential_value >= 75 then
      v_profile_modifier := v_profile_modifier - 16;
      v_reasons := v_reasons || jsonb_build_array(
        'Young high-potential riders strongly prefer stronger sporting projects.'
      );
    elsif v_age <= 29 and v_potential_value >= 70 then
      v_profile_modifier := v_profile_modifier - 10;
      v_reasons := v_reasons || jsonb_build_array(
        'The rider still has strong upside, which makes this move harder.'
      );
    elsif v_age <= 32 and v_potential_value >= 65 then
      v_profile_modifier := v_profile_modifier - 5;
    end if;

    if v_age between 27 and 32 and v_overall_value >= 70 then
      v_profile_modifier := v_profile_modifier - 8;
      v_reasons := v_reasons || jsonb_build_array(
        'Prime-age established riders are difficult to attract below their competitive level.'
      );
    end if;

    if v_age >= 33 and v_overall_value >= 70 then
      if p_offer_salary_weekly >= ceil(v_expected_salary * 1.08)
         and (p_offer_signing_bonus + p_offer_agent_fee) >= (v_bonus_anchor + v_fee_anchor) * 2 then
        v_veteran_relief := 8;
        v_reasons := v_reasons || jsonb_build_array(
          'The rider is older, so a strong financial package can make the move more realistic.'
        );
      else
        v_profile_modifier := v_profile_modifier - 4;
        v_reasons := v_reasons || jsonb_build_array(
          'The rider is older, but still expects a strong financial reason to drop tier.'
        );
      end if;
    end if;

    if v_tier_gap >= 2 and (
      (v_age <= 30 and v_overall_value >= 74)
      or (v_age <= 27 and v_potential_value >= 76)
    ) then
      v_elite_lower_tier_block := true;
      v_hard_block := true;
      v_profile_modifier := v_profile_modifier - 12;
      v_reasons := v_reasons || jsonb_build_array(
        'This is an elite lower-tier target. Signing is extremely difficult without an exceptional package.'
      );
    end if;

    v_reasons := v_reasons || jsonb_build_array(
      'Buyer club tier is below the rider''s current competitive level.'
    );
  end if;

  if p_offer_salary_weekly < v_min_acceptable_salary then
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary is below the rider''s minimum.'
    );
  elsif p_offer_salary_weekly < v_expected_salary then
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary is above minimum, but still below expectation.'
    );
  else
    v_reasons := v_reasons || jsonb_build_array(
      'Weekly salary meets or exceeds the rider''s expectation.'
    );
  end if;

  if p_offer_duration_seasons = v_preferred_duration then
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration matches the rider''s preference.'
    );
  elsif p_offer_duration_seasons < v_preferred_duration then
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration is shorter than the rider prefers.'
    );
  else
    v_reasons := v_reasons || jsonb_build_array(
      'Contract duration is longer than the rider prefers.'
    );
  end if;

  if p_offer_signing_bonus > 0 then
    v_reasons := v_reasons || jsonb_build_array(
      'Signing bonus is helping the package.'
    );
  end if;

  if p_offer_agent_fee > 0 then
    v_reasons := v_reasons || jsonb_build_array(
      'Agent fee is helping the package.'
    );
  end if;

  -- Compress exceptionally strong offers gradually, instead of flattening them at 100.
  v_raw_score := v_salary_score +
      v_duration_score +
      v_bonus_score +
      v_fee_score +
      v_tier_score +
      v_profile_modifier + v_veteran_relief + public.team_policy_contract_happiness_bonus_v1(v_buyer_club_id);
  v_total_score := round(greatest(0::numeric, case
    when v_raw_score <= 90 then v_raw_score
    else 90 + 10 * (v_raw_score - 90) / (20 + v_raw_score - 90)
  end))::integer;

  v_acceptance_percent := greatest(2, least(95, v_total_score - 8));
  if p_offer_salary_weekly < v_min_acceptable_salary then
    v_acceptance_percent := greatest(2, round(v_acceptance_percent * 0.40)::integer);
  end if;

  v_acceptance_band := case
    when v_acceptance_percent < 20 then 'very_low'
    when v_acceptance_percent < 40 then 'low'
    when v_acceptance_percent < 60 then 'moderate'
    when v_acceptance_percent < 80 then 'high'
    else 'very_high'
  end;

  if p_offer_salary_weekly < greatest(1, floor(v_min_acceptable_salary * 0.85)::integer) then
    v_predicted_outcome := 'decline';
    v_primary_reason := 'salary_too_low';
    v_summary_text := 'The package is very unlikely to work because salary is far below the rider''s minimum.';

  elsif p_offer_salary_weekly < v_min_acceptable_salary then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'salary_too_low';
    v_summary_text := 'The package is unlikely to be accepted because salary is below the rider''s minimum.';

  elsif p_offer_duration_seasons < greatest(v_preferred_duration - 1, 1) then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'contract_too_short';
    v_summary_text := 'The rider is likely to push back because the contract is too short.';

  elsif p_offer_duration_seasons > v_preferred_duration + 2 then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'contract_too_long';
    v_summary_text := 'The rider is likely to push back because the contract is too long.';

  elsif v_elite_lower_tier_block
    and (
      v_total_score < 92
      or p_offer_salary_weekly < ceil(v_expected_salary * 1.15)
      or (p_offer_signing_bonus + p_offer_agent_fee) < (v_bonus_anchor + v_fee_anchor) * 3
    ) then
    v_predicted_outcome := 'decline';
    v_primary_reason := 'club_tier_too_low';
    v_summary_text := 'This rider is far above the club''s current level. Even a strong package may not be enough.';

  elsif v_tier_gap > 0
    and (
      v_total_score < 84
      or p_offer_salary_weekly < ceil(v_expected_salary * 1.08)
    ) then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'club_tier_too_low';
    v_summary_text := 'The offer is respectable, but the club tier fit is still working against you.';

  elsif v_total_score >= 84 then
    v_predicted_outcome := 'accept';
    v_primary_reason := 'strong_package';
    v_summary_text := 'This package looks strong and has a good chance of being accepted.';

  elsif v_total_score >= 58 then
    v_predicted_outcome := 'counter';
    v_primary_reason := 'package_not_strong_enough';
    v_summary_text := 'The rider will probably continue negotiating, but the package still needs improvement.';

  else
    v_predicted_outcome := 'decline';
    v_primary_reason := 'weak_package';
    v_summary_text := 'This package looks too weak and is likely to be rejected or heavily countered.';
  end if;

  return query
  select
    v_total_score,
    v_acceptance_percent,
    v_acceptance_band,
    v_predicted_outcome,
    v_summary_text,
    v_primary_reason,
    v_salary_score,
    v_duration_score,
    v_bonus_score,
    v_fee_score,
    v_tier_score,
    v_tier_gap,
    v_desired_tier,
    v_club_tier,
    v_hard_block,
    v_reasons;
end;$function$;
