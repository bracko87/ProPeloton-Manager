CREATE OR REPLACE FUNCTION public.admin_submit_rider_transfer_offer(p_listing_id uuid, p_buyer_club_id uuid, p_offered_price bigint, p_actor_user_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(offer_id uuid, listing_id uuid, rider_id uuid, seller_club_id uuid, buyer_club_id uuid, offered_price bigint, status text, negotiation_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_listing public.rider_transfer_listings%rowtype;
  v_now_game_date date;
  v_offer public.rider_transfer_offers%rowtype;
  v_start record;
  v_negotiation_id uuid := null;

  v_seller_owner_user_id public.clubs.owner_user_id%type;
  v_seller_club_name text;
  v_buyer_club_name text;
  v_rider_name text;
begin
  if p_listing_id is null or p_buyer_club_id is null then
    raise exception 'Listing and buyer club are required';
  end if;

  if p_offered_price is null or p_offered_price <= 0 then
    raise exception 'Offer price must be > 0';
  end if;

  select *
  into v_listing
  from public.rider_transfer_listings l
  where l.id = p_listing_id
  for update;

  if not found then
    raise exception 'Transfer listing not found';
  end if;

  if v_listing.status <> 'listed' then
    raise exception 'Listing is not active';
  end if;

  v_now_game_date := public.get_current_game_date_date();

  if v_listing.expires_on_game_date is not null
     and v_now_game_date > v_listing.expires_on_game_date then
    update public.rider_transfer_listings l
    set status = 'expired'
    where l.id = v_listing.id
      and l.status = 'listed';

    update public.riders r
    set release_requested = false
    where r.id = v_listing.rider_id;

    perform public.log_rider_transfer_event(
      p_event_type      => 'listing_expired',
      p_rider_id        => v_listing.rider_id,
      p_listing_id      => v_listing.id,
      p_seller_club_id  => v_listing.seller_club_id,
      p_event_game_date => v_now_game_date,
      p_payload         => jsonb_build_object(
        'reason', 'listing_expired_before_offer',
        'source', 'admin_helper'
      )
    );

    raise exception 'Listing has expired';
  end if;

  if v_listing.seller_club_id = p_buyer_club_id then
    raise exception 'Seller club cannot bid on its own rider';
  end if;

  if exists (
    select 1
    from public.club_riders cr
    where cr.club_id = p_buyer_club_id
      and cr.rider_id = v_listing.rider_id
  ) then
    raise exception 'Buyer club already has this rider';
  end if;

  -- Human-managed sellers decide whether a below-range offer is acceptable.
  -- AI sellers retain the existing valuation bounds.
  if (p_offered_price < v_listing.min_allowed_price and exists (
       select 1 from public.clubs seller
       where seller.id = v_listing.seller_club_id and seller.is_ai is true
     ))
     or p_offered_price > v_listing.max_allowed_price then
    raise exception 'Offer price must be between % and %',
      v_listing.min_allowed_price,
      v_listing.max_allowed_price;
  end if;

  if exists (
    select 1
    from public.rider_transfer_offers rto
    where rto.listing_id = v_listing.id
      and rto.buyer_club_id = p_buyer_club_id
      and rto.status = 'open'
  ) then
    raise exception
      'An open offer from this club already exists for this listing';
  end if;

  insert into public.rider_transfer_offers (
    listing_id,
    rider_id,
    seller_club_id,
    buyer_club_id,
    offered_price,
    offered_on_game_date,
    expires_on_game_date,
    status,
    metadata
  )
  values (
    v_listing.id,
    v_listing.rider_id,
    v_listing.seller_club_id,
    p_buyer_club_id,
    p_offered_price,
    v_now_game_date,
    case
      when v_listing.expires_on_game_date is null
        then v_now_game_date + 1
      else least(
        v_now_game_date + 1,
        v_listing.expires_on_game_date
      )
    end,
    'open',
    jsonb_build_object(
      'submitted_by', p_actor_user_id,
      'submitted_at', now(),
      'source', 'admin_helper'
    )
  )
  returning *
  into v_offer;

  /*
    A BEFORE INSERT trigger may intentionally return NULL after the AI daily
    offer limit is reached. In that case no row was inserted and v_offer is
    empty. Return a clean non-error result before any event or notification.
  */
  if v_offer.id is null then
    return query
    select
      null::uuid,
      v_listing.id,
      v_listing.rider_id,
      v_listing.seller_club_id,
      p_buyer_club_id,
      p_offered_price,
      'skipped_daily_ai_offer_limit'::text,
      null::uuid;
    return;
  end if;

  select
    c.owner_user_id,
    coalesce(
      to_jsonb(c)->>'name',
      to_jsonb(c)->>'club_name',
      to_jsonb(c)->>'display_name',
      c.id::text
    )
  into
    v_seller_owner_user_id,
    v_seller_club_name
  from public.clubs c
  where c.id = v_listing.seller_club_id;

  select
    coalesce(
      to_jsonb(c)->>'name',
      to_jsonb(c)->>'club_name',
      to_jsonb(c)->>'display_name',
      c.id::text
    )
  into v_buyer_club_name
  from public.clubs c
  where c.id = v_offer.buyer_club_id;

  select
    coalesce(
      nullif(trim(concat_ws(
        ' ',
        nullif(to_jsonb(r)->>'first_name', ''),
        nullif(to_jsonb(r)->>'last_name', '')
      )), ''),
      nullif(trim(concat_ws(
        ' ',
        nullif(to_jsonb(r)->>'rider_first_name', ''),
        nullif(to_jsonb(r)->>'rider_last_name', '')
      )), ''),
      nullif(to_jsonb(r)->>'full_name', ''),
      nullif(to_jsonb(r)->>'display_name', ''),
      nullif(to_jsonb(r)->>'name', ''),
      nullif(to_jsonb(r)->>'rider_name', ''),
      r.id::text
    )
  into v_rider_name
  from public.riders r
  where r.id = v_listing.rider_id;

  v_seller_club_name :=
    coalesce(
      v_seller_club_name,
      v_listing.seller_club_id::text
    );

  v_buyer_club_name :=
    coalesce(
      v_buyer_club_name,
      v_offer.buyer_club_id::text
    );

  v_rider_name :=
    coalesce(
      v_rider_name,
      v_listing.rider_id::text
    );

  if v_seller_owner_user_id is not null then
    perform public.create_transfer_notification(
      p_user_id => v_seller_owner_user_id,
      p_type_code => 'TRANSFER_OFFER_RECEIVED',
      p_title => 'Transfer offer received',
      p_message => format(
        '%s offered %s for %s.',
        v_buyer_club_name,
        public.format_money_us(v_offer.offered_price),
        v_rider_name
      ),
      p_offer_id => v_offer.id,
      p_listing_id => v_listing.id,
      p_rider_id => v_listing.rider_id,
      p_action_url => format(
        '/dashboard/transfers?activity=outgoing&offerId=%s',
        v_offer.id
      ),
      p_payload_json => jsonb_build_object(
        'offer_id', v_offer.id,
        'listing_id', v_listing.id,
        'rider_id', v_listing.rider_id,
        'rider_name', v_rider_name,
        'buyer_club_id', v_offer.buyer_club_id,
        'buyer_club_name', v_buyer_club_name,
        'seller_club_id', v_listing.seller_club_id,
        'seller_club_name', v_seller_club_name,
        'offered_price', v_offer.offered_price,
        'asking_price', v_listing.asking_price,
        'status', v_offer.status,
        'expires_on_game_date',
          v_offer.expires_on_game_date,
        'offer_path', format(
          '/dashboard/transfers?activity=outgoing&offerId=%s',
          v_offer.id
        ),
        'rider_profile_path', format(
          '/dashboard/my-riders/%s',
          v_listing.rider_id
        )
      )
    );
  end if;

  perform public.log_rider_transfer_event(
    p_event_type      => 'offer_created',
    p_rider_id        => v_offer.rider_id,
    p_listing_id      => v_offer.listing_id,
    p_offer_id        => v_offer.id,
    p_seller_club_id  => v_offer.seller_club_id,
    p_buyer_club_id   => v_offer.buyer_club_id,
    p_actor_user_id   => p_actor_user_id,
    p_event_game_date => v_now_game_date,
    p_payload         => jsonb_build_object(
      'offered_price', v_offer.offered_price,
      'expires_on_game_date',
        v_offer.expires_on_game_date,
      'source', 'admin_helper'
    )
  );

  if p_offered_price >= v_listing.asking_price then
    select *
    into v_start
    from public._start_rider_transfer_negotiation_internal(
      p_offer_id => v_offer.id,
      p_accepted_by => p_actor_user_id,
      p_auto_accepted => true
    );

    v_negotiation_id := v_start.negotiation_id;

    select *
    into v_offer
    from public.rider_transfer_offers o
    where o.id = v_offer.id;

    perform public.log_rider_transfer_event(
      p_event_type      => 'offer_auto_accepted_by_price',
      p_rider_id        => v_offer.rider_id,
      p_listing_id      => v_offer.listing_id,
      p_offer_id        => v_offer.id,
      p_negotiation_id  => v_negotiation_id,
      p_seller_club_id  => v_offer.seller_club_id,
      p_buyer_club_id   => v_offer.buyer_club_id,
      p_actor_user_id   => p_actor_user_id,
      p_event_game_date => v_now_game_date,
      p_payload         => jsonb_build_object(
        'offered_price', v_offer.offered_price,
        'asking_price', v_listing.asking_price,
        'status', v_offer.status,
        'source', 'admin_helper'
      )
    );
  end if;

  return query
  select
    v_offer.id,
    v_offer.listing_id,
    v_offer.rider_id,
    v_offer.seller_club_id,
    v_offer.buyer_club_id,
    v_offer.offered_price,
    v_offer.status,
    v_negotiation_id;
end;
$function$;


CREATE OR REPLACE FUNCTION public.ai_review_club_for_transfer_buys(p_club_id uuid)
 RETURNS TABLE(action_taken text, listing_id uuid, rider_id uuid, offer_id uuid, offered_price bigint)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_candidate record;
  v_offer_price bigint;
  v_offer_result record;
  v_cfg record;
  v_cash_balance bigint;
  v_first_squad_count integer := 0;
  v_today date;
  v_human_offers_today integer;
  v_prefer_human boolean;
begin
  select count(*)::integer
  into v_first_squad_count
  from public.club_riders cr
  where cr.club_id = p_club_id;

  if v_first_squad_count >= 18 then
    return query
    select
      'skipped_squad_full'::text,
      null::uuid,
      null::uuid,
      null::uuid,
      null::bigint;
    return;
  end if;

  select *
  into v_cfg
  from public.get_market_ai_config();

  select c.cash_balance::bigint
  into v_cash_balance
  from public.clubs c
  where c.id = p_club_id;

  v_today := public.get_market_game_date();

  -- Prefer user listings for up to 40% of the existing daily AI bid budget.
  -- Unused priority capacity remains available to other listings.
  select count(*) into v_human_offers_today
  from public.rider_transfer_offers o
  join public.clubs seller on seller.id = o.seller_club_id
  join public.clubs buyer on buyer.id = o.buyer_club_id
  where o.offered_on_game_date = v_today
    and buyer.is_ai is true and seller.is_ai is false;
  v_prefer_human := v_human_offers_today < ceil(coalesce(v_cfg.transfer_buyer_daily_limit, 60) * 0.40);

  select
    rtl.id as listing_id,
    rtl.rider_id,
    rtl.asking_price,
    rtl.min_allowed_price,
    rtl.max_allowed_price,
    seller.is_ai as seller_is_ai,
    r.market_value,
    r.potential,
    r.morale,
    r.birth_date,
    (
      (
        case
          when coalesce(r.market_value, 0) > 0
            then (
              (
                coalesce(r.market_value, 0)
                - rtl.asking_price
              )::numeric
              / r.market_value
            ) * 100
          else 0
        end
      )
      + (coalesce(r.potential, 50) - 50) * 0.6
      + greatest(
          0,
          35 - coalesce(
            greatest(
              0,
              extract(year from age(v_today, r.birth_date))::integer
            ),
            35
          )
        ) * 0.8
      + (coalesce(r.morale, 50) - 50) * 0.2
    ) as buy_score
  into v_candidate
  from public.rider_transfer_listings rtl
  join public.riders r
    on r.id = rtl.rider_id
  join public.clubs seller on seller.id = rtl.seller_club_id
  left join lateral (
    select count(*) filter (where o.offered_on_game_date = v_today)::int as today_count,
           count(*) filter (where o.status = 'open' and (o.expires_on_game_date is null or o.expires_on_game_date >= v_today))::int as open_count
    from public.rider_transfer_offers o
    join public.clubs b on b.id = o.buyer_club_id and b.is_ai is true
    where o.listing_id = rtl.id and seller.is_ai is false
  ) human_bids on true
  where rtl.status = 'listed'
    and (rtl.expires_on_game_date is null or rtl.expires_on_game_date >= v_today)
    and seller.deleted_at is null
    and (seller.is_ai is true or seller.is_active is true)
    and not exists (
      select 1
      from public.club_roster_country_rules rule
      where rule.club_id = p_club_id
        and rule.rule_key = 'national_team_country_lock_v1'
        and rule.is_active = true
        and r.country_code is distinct from rule.allowed_country_code
    )
    and rtl.seller_club_id <> p_club_id
    and not exists (
      select 1
      from public.club_riders cr
      where cr.club_id = p_club_id
        and cr.rider_id = rtl.rider_id
    )
    and not exists (
      select 1
      from public.rider_transfer_offers rto
      where rto.listing_id = rtl.id
        and rto.buyer_club_id = p_club_id
        and rto.status in (
          'open',
          'club_accepted',
          'completed'
        )
    )
    and (
      (seller.is_ai is false and human_bids.today_count < 2 and human_bids.open_count < 3)
      or (seller.is_ai is true and not exists (
        select 1 from public.rider_transfer_offers rto_today
        where rto_today.listing_id = rtl.id
          and rto_today.offered_on_game_date = v_today
      ))
    )
    and not exists (
      select 1 from public.rider_transfer_offers o
      where o.listing_id = rtl.id and o.status = 'club_accepted'
    )
  order by
    case when v_prefer_human then seller.is_ai else not seller.is_ai end,
    case when seller.is_ai is false then human_bids.today_count else 0 end,
    buy_score desc,
    rtl.asking_price asc
  limit 1;

  if v_candidate.listing_id is null then
    return query
    select
      'skipped_no_candidate'::text,
      null::uuid,
      null::uuid,
      null::uuid,
      null::bigint;
    return;
  end if;

  if coalesce(v_candidate.market_value, 0) > 0
     and v_candidate.asking_price
         <= v_candidate.market_value then
    v_offer_price := floor(
      v_candidate.asking_price
      * v_cfg.transfer_bid_pct_below_asking
    )::bigint;
  else
    v_offer_price := floor(
      v_candidate.asking_price
      * v_cfg.transfer_bid_pct_above_market
    )::bigint;
  end if;

  v_offer_price := greatest(v_offer_price, 1000);
  -- Keep AI-to-AI bids within legal bounds and allow genuine below-minimum
  -- offers to human sellers without automatic acceptance.
  if v_candidate.seller_is_ai then
    v_offer_price := greatest(v_offer_price, coalesce(v_candidate.min_allowed_price, 1));
  end if;
  v_offer_price := least(v_offer_price, coalesce(v_candidate.max_allowed_price, v_offer_price));

  if not coalesce(
       v_cfg.ignore_ai_cash_constraints,
       false
     )
     and coalesce(v_cash_balance, 0) - v_offer_price
       < coalesce(v_cfg.min_club_cash_reserve, 0) then
    return query
    select
      'skipped_cash_reserve'::text,
      null::uuid,
      null::uuid,
      null::uuid,
      null::bigint;
    return;
  end if;

  select *
  into v_offer_result
  from public.admin_submit_rider_transfer_offer(
    v_candidate.listing_id::uuid,
    p_club_id::uuid,
    v_offer_price::bigint,
    null::uuid
  )
  limit 1;

  if v_offer_result.offer_id is null then
    return query
    select
      'skipped_daily_offer_limit'::text,
      v_candidate.listing_id::uuid,
      v_candidate.rider_id::uuid,
      null::uuid,
      v_offer_price::bigint;
    return;
  end if;

  return query
  select
    'offered'::text,
    v_candidate.listing_id::uuid,
    v_candidate.rider_id::uuid,
    v_offer_result.offer_id::uuid,
    v_offer_price::bigint;
end;
$function$;


CREATE OR REPLACE FUNCTION public.run_ai_transfer_buyer_job()
 RETURNS TABLE(clubs_reviewed integer, offers_created integer, skipped_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_reviewed integer := 0;
  v_offers integer := 0;
  v_skipped integer := 0;

  v_today date;
  v_cfg record;
  v_row record;
  v_result record;

  v_daily_limit integer := 0;
  v_existing_ai_offers_today integer := 0;
  v_remaining_offer_slots integer := 0;
begin
  v_today := public.get_market_game_date();

  select *
  into v_cfg
  from public.get_market_ai_config();

  v_daily_limit := greatest(0, coalesce(v_cfg.transfer_buyer_daily_limit, 60));

  /*
    Important:
    Make the buyer job idempotent per game date.

    Without this lock + count, the job can be run twice on the same game date
    and create another full batch of AI offers from different AI buyer clubs.
  */
  perform pg_advisory_xact_lock(
    hashtext('run_ai_transfer_buyer_job:' || v_today::text)
  );

  select count(*)
  into v_existing_ai_offers_today
  from public.rider_transfer_offers rto
  join public.clubs buyer on buyer.id = rto.buyer_club_id
  where buyer.is_ai = true
    and rto.offered_on_game_date = v_today;

  v_remaining_offer_slots := greatest(
    0,
    v_daily_limit - v_existing_ai_offers_today
  );

  if v_remaining_offer_slots <= 0 then
    return query
    select 0::integer, 0::integer, 0::integer;
    return;
  end if;

  for v_row in
    with eligible_ai_buyer_clubs as (
      select c.id
      from public.clubs c
      where c.deleted_at is null
        and c.is_ai = true
        and c.club_type = 'main'
        and c.parent_club_id is null
        and (select count(*) from public.club_riders cr where cr.club_id = c.id) < 18
        and not exists (
          select 1
          from public.rider_transfer_offers rto
          where rto.buyer_club_id = c.id
            and rto.offered_on_game_date = v_today
        )
    )
    select id
    from eligible_ai_buyer_clubs
    order by random()
    limit v_remaining_offer_slots
  loop
    v_reviewed := v_reviewed + 1;

    begin
      select *
      into v_result
      from public.ai_review_club_for_transfer_buys(v_row.id)
      limit 1;
    exception when others then
      if public.market_ai_is_skippable_roster_exception_v1(sqlstate, sqlerrm)
         or (sqlstate = 'P0001' and sqlerrm in (
           'Listing is not active', 'Listing has expired',
           'Buyer club already has this rider',
           'An open offer from this club already exists for this listing'
         )) then
        v_skipped := v_skipped + 1;
        continue;
      end if;
      raise;
    end;

    if v_result.action_taken = 'offered' then
      v_offers := v_offers + 1;
    else
      v_skipped := v_skipped + 1;
    end if;
  end loop;

  return query
  select v_reviewed, v_offers, v_skipped;
end;
$function$;
