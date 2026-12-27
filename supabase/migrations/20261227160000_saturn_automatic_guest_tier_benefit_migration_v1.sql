-- Automatic guest-to-registered tier migration orchestration.
-- Draft implementation only: isolated CI/runtime validation required before deployment.
-- Keeps the original Auth UUID, club, riders, assets, race history and finance ledger.
-- Uses existing competition-safe placement and tier alignment routines.

create table if not exists private.saturn_converted_team_benefit_receipts_v1 (
  user_id uuid primary key references auth.users(id),
  club_id uuid not null unique references public.clubs(id),
  destination_tier public.club_tier not null,
  status text not null check (status in ('applied','sponsor_pending')),
  rider_count integer not null default 0,
  overall_before numeric,
  overall_after numeric,
  cash_before numeric,
  cash_after numeric,
  sponsor_result jsonb not null default '{}'::jsonb,
  sponsor_target_season integer,
  last_error text,
  applied_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table private.saturn_converted_team_benefit_receipts_v1 enable row level security;
revoke all on table private.saturn_converted_team_benefit_receipts_v1
  from public, anon, authenticated;

create table if not exists private.saturn_converted_team_migration_jobs_v1 (
  user_id uuid primary key references auth.users(id),
  club_id uuid not null unique references public.clubs(id),
  status text not null default 'pending'
    check (status in ('pending','completed','failed')),
  last_result jsonb not null default '{}'::jsonb,
  attempts integer not null default 0,
  last_error text,
  next_attempt_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);
alter table private.saturn_converted_team_migration_jobs_v1 enable row level security;
revoke all on table private.saturn_converted_team_migration_jobs_v1
  from public, anon, authenticated;

-- Replace the legacy promotion aligner with a ledger-derived entitlement calculation.
-- Current cash is recorded for audit only; it is never used to calculate funding.
alter table private.saturn_converted_promotion_alignment_v1
  add column if not exists starting_cash_credited_before numeric not null default 0,
  add column if not exists funding_transaction_id uuid;

create or replace function private.saturn_align_converted_team_v1(p_club_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_place record;
  v_club record;
  v_profile public.team_tier_balance_profiles%rowtype;
  v_n integer;
  v_gain integer;
  v_before numeric;
  v_after numeric;
  v_target numeric;
  v_prior_funding numeric := 0;
  v_delta numeric := 0;
  v_cash_after numeric;
  v_reserved integer;
  v_funding_tx uuid;
  v_old_finance_internal text := coalesce(current_setting('finance.internal',true),'');
begin
  if p_club_id is null then raise exception 'Club ID required'; end if;
  perform pg_advisory_xact_lock(hashtextextended('saturn-align:'||p_club_id::text,81));

  if exists(select 1 from private.saturn_converted_promotion_alignment_v1 a where a.club_id=p_club_id) then
    return jsonb_build_object('status','already_applied','club_id',p_club_id);
  end if;

  select p.user_id,p.from_club_tier,p.to_club_tier,p.to_world_tier into v_place
  from private.saturn_converted_team_placements_v1 p where p.club_id=p_club_id;
  if not found or v_place.from_club_tier::text <> 'amateur'
     or v_place.to_club_tier::text not in ('continental','proteam','worldteam') then
    raise exception 'Not an approved converted team placement';
  end if;

  select c.id,c.owner_user_id,c.club_tier,c.world_tier,c.cash_balance into v_club
  from public.clubs c where c.id=p_club_id and c.owner_user_id=v_place.user_id
    and c.club_tier=v_place.to_club_tier and c.world_tier=v_place.to_world_tier
    and c.club_type='main' and c.is_active and not c.is_ai and c.deleted_at is null
    for update;
  if not found or
    not exists(select 1 from private.saturn_test_accounts_v1 s join auth.users u on u.id=s.user_id
      where s.club_id=p_club_id and s.user_id=v_place.user_id and s.converted_at is not null
        and u.is_anonymous is false and u.deleted_at is null) or
    not exists(select 1 from public.club_memberships m where m.club_id=p_club_id
      and m.user_id=v_place.user_id and m.role='owner') then
    raise exception 'Permanent owner, placement or club is not verified';
  end if;

  if public.season_transition_guard_active_v1() then
    raise exception 'Cannot align skills during season transition';
  end if;
  if exists(select 1 from public.club_riders cr join public.club_riders other
    on other.rider_id=cr.rider_id where cr.club_id=p_club_id and other.club_id<>p_club_id) then
    raise exception 'Cannot align shared riders';
  end if;
  if exists(select 1 from public.race_team_entries e left join public.races r on r.id=e.race_id
    where (e.club_id=p_club_id or e.participating_club_id=p_club_id)
      and coalesce(r.status,'unknown') not in ('completed','finished','cancelled'))
   or exists(select 1 from public.race_team_applications a left join public.races r on r.id=a.race_id
    where a.team_id=p_club_id and coalesce(r.status,'unknown') not in ('completed','finished','cancelled')) then
    raise exception 'Race commitments prevent alignment';
  end if;

  select * into v_profile from public.team_tier_balance_profiles
  where tier_key=public._get_club_balance_tier_key(p_club_id);
  if not found or v_profile.starting_cash_user<=0 or v_profile.avg_overall_target<=0 then
    raise exception 'Missing official destination tier profile';
  end if;

  select count(*),avg(r.overall)::numeric into v_n,v_before
  from public.club_riders cr join public.riders r on r.id=cr.rider_id
  where cr.club_id=p_club_id and r.availability_status is distinct from 'retired';
  if v_n<8 or v_before is null then raise exception 'Incomplete starter rider roster'; end if;

  v_gain:=greatest(0,least(30,round(v_profile.avg_overall_target-v_before)::integer));
  v_target:=v_profile.starting_cash_user;

  -- Only original starting-capital credits count toward this entitlement.
  -- Ordinary income, sponsor payments, prizes, loans, transfers and current
  -- cash balance are deliberately excluded. Voided source credits are excluded.
  select coalesce(sum(e.amount),0)::numeric into v_prior_funding
  from finance.accounts a
  join finance.entries e on e.account_id=a.id
  join finance.transactions t on t.id=e.transaction_id
  where a.club_id=p_club_id and a.currency='CASH' and a.kind='main'
    and e.amount>0 and t.type='new_club_bonus'
    and (
      t.metadata->>'source'='team_tier_balance_profiles'
      or t.metadata->>'reason'='new_club_starting_cash_delta'
      or t.metadata->>'reason'='saturn_converted_starting_cash_v2'
    )
    and not exists(
      select 1 from finance.transaction_voids tv
      where tv.source_transaction_id=t.id
    );

  v_delta:=greatest(0,v_target-v_prior_funding);

  insert into private.saturn_converted_promotion_alignment_v1
    (club_id,user_id,destination_tier,riders_updated,skill_gain,overall_before,overall_after,
     cash_before,cash_target,cash_delta,cash_after,starting_cash_credited_before,funding_transaction_id)
  values
    (p_club_id,v_place.user_id,v_place.to_club_tier::text,v_n,v_gain,v_before,v_before,
     v_club.cash_balance,v_target,v_delta,v_club.cash_balance,v_prior_funding,null)
  on conflict(club_id) do nothing returning 1 into v_reserved;
  if v_reserved is null then
    return jsonb_build_object('status','already_applied','club_id',p_club_id);
  end if;

  if v_gain>0 then
    update public.riders r set
      sprint=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.sprint+v_gain)),
      climbing=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.climbing+v_gain)),
      time_trial=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.time_trial+v_gain)),
      endurance=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.endurance+v_gain)),
      flat=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.flat+v_gain)),
      recovery=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.recovery+v_gain)),
      resistance=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.resistance+v_gain)),
      race_iq=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.race_iq+v_gain)),
      teamwork=least((case when r.role::text='Leader' then v_profile.rare_cap_overall else v_profile.rider_max_overall end),greatest(v_profile.rider_min_overall,r.teamwork+v_gain)),
      potential=least(v_profile.potential_max,greatest(v_profile.potential_min,r.potential+v_gain))
    where r.id in(select cr.rider_id from public.club_riders cr where cr.club_id=p_club_id)
      and r.availability_status is distinct from 'retired';
  end if;

  if v_delta>0 then
    perform set_config('finance.internal','1',true);
    select public.finance_credit_to_club(
      p_club_id,
      v_delta::bigint,
      'new_club_bonus',
      'TREASURY',
      'saturn_converted_starting_cash_v2:'||p_club_id::text||':'||v_place.to_club_tier::text||':'||v_target::text,
      jsonb_build_object(
        'reason','saturn_converted_starting_cash_v2',
        'source','saturn_guest_conversion',
        'club_id',p_club_id,
        'destination_tier',v_place.to_club_tier::text,
        'starting_cash_entitlement',v_target,
        'prior_starting_cash_credits',v_prior_funding,
        'credit_amount',v_delta
      )
    ) into v_funding_tx;
    perform set_config('finance.internal',v_old_finance_internal,true);
  end if;

  select avg(r.overall)::numeric into v_after
  from public.club_riders cr join public.riders r on r.id=cr.rider_id
  where cr.club_id=p_club_id and r.availability_status is distinct from 'retired';
  select c.cash_balance into v_cash_after from public.clubs c where c.id=p_club_id;

  update private.saturn_converted_promotion_alignment_v1 set
    overall_after=v_after,
    cash_after=v_cash_after,
    cash_delta=v_delta,
    starting_cash_credited_before=v_prior_funding,
    funding_transaction_id=v_funding_tx
  where club_id=p_club_id;

  return jsonb_build_object(
    'status','applied','club_id',p_club_id,'rider_count',v_n,
    'overall_before',round(v_before,1),'overall_after',round(v_after,1),
    'cash_before',v_club.cash_balance,'cash_after',v_cash_after,
    'starting_cash_entitlement',v_target,
    'prior_starting_cash_credits',v_prior_funding,
    'credited',v_delta,'funding_transaction_id',v_funding_tx
  );
end;
$function$;

-- Apply tier-specific rider values after placement. The existing alignment
-- routine owns the one-time skill and starting-cash ledger adjustment.
-- Existing signed sponsor contracts are preserved. Missing current-season
-- tier-level sponsor offers are generated by the canonical sponsor engine.
create or replace function private.saturn_apply_converted_team_benefits_v1(
  p_user_id uuid,
  p_club_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_club record;
  v_profile public.team_tier_balance_profiles%rowtype;
  v_alignment jsonb;
  v_sponsor_result jsonb := '{}'::jsonb;
  v_sponsor_error text;
  v_current_season integer;
  v_sponsor_target_season integer;
  v_existing_offer_count integer := 0;
  v_mismatched_offer_count integer := 0;
  v_rider_count integer;
  v_overall_before numeric;
  v_overall_after numeric;
  v_cash_before numeric;
  v_cash_after numeric;
begin
  if p_user_id is null or p_club_id is null then
    raise exception 'User and club IDs are required';
  end if;
  if auth.uid() is distinct from p_user_id then
    raise exception 'Only the converted account may apply its tier benefits'
      using errcode='42501';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended('saturn-converted-benefits:'||p_club_id::text,83)
  );

  select c.id,c.owner_user_id,c.club_tier,c.world_tier,c.cash_balance
    into v_club
  from public.clubs c
  where c.id=p_club_id and c.owner_user_id=p_user_id
    and c.club_type='main' and c.is_ai is false
    and c.is_active is true and c.deleted_at is null
  for update;
  if not found then
    raise exception 'Converted team ownership could not be verified'
      using errcode='42501';
  end if;

  if not exists (
    select 1 from private.saturn_converted_team_placements_v1 p
    where p.user_id=p_user_id and p.club_id=p_club_id
      and p.to_club_tier=v_club.club_tier
      and p.to_world_tier=v_club.world_tier
  ) then
    raise exception 'A verified higher-tier placement is required before benefits'
      using errcode='42501';
  end if;

  if exists (
    select 1 from private.saturn_converted_team_benefit_receipts_v1 r
    where r.user_id=p_user_id and r.club_id=p_club_id
      and r.status='applied'
  ) then
    return jsonb_build_object('status','already_applied','club_id',p_club_id);
  end if;

  select * into v_profile
  from public.team_tier_balance_profiles
  where tier_key=public._get_club_balance_tier_key(p_club_id);
  if not found then
    raise exception 'Official destination tier balance profile is missing';
  end if;

  select count(*),avg(r.overall)::numeric
    into v_rider_count,v_overall_before
  from public.club_riders cr
  join public.riders r on r.id=cr.rider_id
  where cr.club_id=p_club_id
    and r.availability_status is distinct from 'retired';
  if v_rider_count < 8 or v_overall_before is null then
    raise exception 'Converted team has an incomplete active rider roster';
  end if;

  v_cash_before := v_club.cash_balance;

  -- Existing function is the canonical one-time skill and starting-cash
  -- alignment, backed by its own idempotency receipt and finance helper.
  v_alignment := private.saturn_align_converted_team_v1(p_club_id);

  -- Reprice retained rider contracts using the official destination-tier
  -- salary bounds and the canonical salary calculation. Rider IDs, roles,
  -- contract expiry and roster membership remain unchanged.
  update public.riders r
  set salary = greatest(
    case when r.role::text='Leader'
      then v_profile.leader_salary_min else v_profile.normal_salary_min end,
    least(
      case when r.role::text='Leader'
        then v_profile.leader_salary_max else v_profile.normal_salary_max end,
      public.calculate_initial_rider_weekly_salary(
        v_club.club_tier,
        r.overall,
        public.get_age_years_on_game_date(r.birth_date),
        r.potential
      )
    )
  )
  where r.id in (
    select cr.rider_id from public.club_riders cr where cr.club_id=p_club_id
  )
  and r.availability_status is distinct from 'retired';

  -- Market value is recalculated only after salary and skill alignment.
  -- Respect manually fixed asking prices.
  update public.riders r
  set market_value=public.calculate_rider_market_value_v1(r.id),
      asking_price=case
        when coalesce(r.asking_price_manual,false) then r.asking_price
        else public.calculate_rider_market_value_v1(r.id)
      end
  where r.id in (
    select cr.rider_id from public.club_riders cr where cr.club_id=p_club_id
  )
  and r.availability_status is distinct from 'retired';

  select avg(r.overall)::numeric into v_overall_after
  from public.club_riders cr
  join public.riders r on r.id=cr.rider_id
  where cr.club_id=p_club_id
    and r.availability_status is distinct from 'retired';

  select c.cash_balance into v_cash_after
  from public.clubs c where c.id=p_club_id;

  -- Keep current signed sponsor contracts untouched during the season.
  -- The next-season offer cycle uses the canonical tier-aware generator; it
  -- creates offers only, never signs a sponsor on the manager's behalf.
  v_current_season := public.season_from_game_timestamp(public.get_current_game_timestamp());
  select r.sponsor_target_season into v_sponsor_target_season
  from private.saturn_converted_team_benefit_receipts_v1 r
  where r.user_id=p_user_id and r.club_id=p_club_id;
  v_sponsor_target_season := coalesce(v_sponsor_target_season,v_current_season+1);

  if v_current_season < v_sponsor_target_season then
    v_sponsor_error := 'deferred_until_next_season';
    v_sponsor_result := jsonb_build_object(
      'status','deferred_until_next_season',
      'target_season',v_sponsor_target_season
    );
  else
    begin
      select
        count(*) filter (where o.status='offered'),
        count(*) filter (
          where o.status='offered'
            and o.metadata->>'club_tier' is distinct from v_club.club_tier::text
        )
      into v_existing_offer_count,v_mismatched_offer_count
      from public.club_sponsor_offers o
      where o.club_id=p_club_id and o.season_number=v_current_season;

      if v_existing_offer_count=0 or v_mismatched_offer_count>0 then
        -- p_force replaces only unsigned offers. Accepted offers and signed
        -- club_sponsors remain intact; replacement offers use the new tier.
        select to_jsonb(o) into v_sponsor_result
        from public.sponsor_generate_offers_core_v1(p_club_id,true) o;
        if v_sponsor_result is null then
          raise exception 'Canonical next-season sponsor generator returned no result';
        end if;
      else
        v_sponsor_result := jsonb_build_object(
          'status','next_season_offers_already_match_destination_tier',
          'season_number',v_current_season,
          'existing_offer_count',v_existing_offer_count
        );
      end if;
    exception when others then
      v_sponsor_error := sqlerrm;
      v_sponsor_result := jsonb_build_object('status','retry_required');
    end;
  end if;

  insert into private.saturn_converted_team_benefit_receipts_v1(
    user_id,club_id,destination_tier,status,rider_count,
    overall_before,overall_after,cash_before,cash_after,
    sponsor_result,sponsor_target_season,last_error,applied_at,updated_at
  ) values (
    p_user_id,p_club_id,v_club.club_tier,
    case when v_sponsor_error is null then 'applied' else 'sponsor_pending' end,
    v_rider_count,v_overall_before,v_overall_after,
    v_cash_before,v_cash_after,v_sponsor_result,v_sponsor_target_season,v_sponsor_error,now(),now()
  )
  on conflict (user_id) do update
  set status=excluded.status,
      rider_count=excluded.rider_count,
      overall_before=excluded.overall_before,
      overall_after=excluded.overall_after,
      cash_before=excluded.cash_before,
      cash_after=excluded.cash_after,
      sponsor_result=excluded.sponsor_result,
      sponsor_target_season=coalesce(private.saturn_converted_team_benefit_receipts_v1.sponsor_target_season,excluded.sponsor_target_season),
      last_error=excluded.last_error,
      updated_at=now();

  return jsonb_build_object(
    'status',case when v_sponsor_error is null then 'applied' else 'sponsor_pending' end,
    'club_id',p_club_id,
    'destination_tier',v_club.club_tier::text,
    'rider_count',v_rider_count,
    'overall_before',round(v_overall_before,2),
    'overall_after',round(v_overall_after,2),
    'cash_before',v_cash_before,
    'cash_after',v_cash_after,
    'alignment',v_alignment,
    'sponsors',v_sponsor_result,
    'sponsor_target_season',v_sponsor_target_season,
    'sponsor_error',v_sponsor_error
  );
end;
$function$;
revoke all on function private.saturn_apply_converted_team_benefits_v1(uuid,uuid)
  from public,anon,authenticated;

-- One orchestrator is used by both email and Google conversion. Pending
-- race/season/capacity cases are durably queued and retried; no team is left
-- silently in Amateur because the browser closed after email confirmation.
create or replace function private.saturn_process_converted_team_migration_v1(
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_trial record;
  v_club record;
  v_placement jsonb;
  v_benefits jsonb;
  v_status text;
begin
  if p_user_id is null or auth.uid() is distinct from p_user_id then
    raise exception 'Only the converted account may process its team migration'
      using errcode='42501';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended('saturn-converted-owner:'||p_user_id::text,49)
  );

  select t.club_id,t.converted_at into v_trial
  from public.saturn_test_accounts_v1 t
  where t.user_id=p_user_id
  for update;
  if not found or v_trial.converted_at is null then
    raise exception 'Verified permanent conversion is required'
      using errcode='42501';
  end if;

  select c.id,c.club_tier,c.world_tier into v_club
  from public.clubs c
  where c.id=v_trial.club_id and c.owner_user_id=p_user_id
    and c.club_type='main' and c.is_ai is false
    and c.is_active and c.deleted_at is null
  for update;
  if not found then
    raise exception 'Original team could not be verified'
      using errcode='42501';
  end if;

  v_placement := public.saturn_place_converted_test_team_v1();
  v_status := coalesce(v_placement->>'status','unknown');

  if coalesce((v_placement->>'placed')::boolean,false)
     or v_status in ('moved_to_ai_slot','moved_to_approved_vacancy','already_placed') then
    -- Placement updates the club row. Refresh the record before downstream
    -- salary/funding work so all calculations use the destination tier.
    select c.id,c.club_tier,c.world_tier into v_club
    from public.clubs c
    where c.id=v_trial.club_id and c.owner_user_id=p_user_id
      and c.club_type='main' and c.is_ai is false
      and c.is_active and c.deleted_at is null
    for update;
    if not found then
      raise exception 'Converted team disappeared after tier placement';
    end if;

    v_benefits := private.saturn_apply_converted_team_benefits_v1(
      p_user_id,v_club.id
    );

    if v_benefits->>'status' in ('applied','already_applied') then
      insert into private.saturn_converted_team_migration_jobs_v1(
        user_id,club_id,status,last_result,attempts,last_error,
        next_attempt_at,updated_at,completed_at
      ) values (
        p_user_id,v_club.id,'completed',
        jsonb_build_object('placement',v_placement,'benefits',v_benefits),
        1,null,now(),now(),now()
      )
      on conflict (user_id) do update
      set status='completed',
          last_result=excluded.last_result,
          attempts=private.saturn_converted_team_migration_jobs_v1.attempts+1,
          last_error=null,updated_at=now(),completed_at=now();

      return jsonb_build_object(
        'status','completed','placement',v_placement,'benefits',v_benefits
      );
    elsif v_benefits->>'status'='sponsor_pending' then
      insert into private.saturn_converted_team_migration_jobs_v1(
        user_id,club_id,status,last_result,attempts,last_error,
        next_attempt_at,updated_at
      ) values (
        p_user_id,v_club.id,'pending',
        jsonb_build_object('placement',v_placement,'benefits',v_benefits),
        1,v_benefits->>'sponsor_error',now()+interval '30 minutes',now()
      )
      on conflict (user_id) do update
      set status='pending',last_result=excluded.last_result,
          attempts=private.saturn_converted_team_migration_jobs_v1.attempts+1,
          last_error=excluded.last_error,
          next_attempt_at=excluded.next_attempt_at,
          updated_at=now(),completed_at=null;
      return jsonb_build_object(
        'status','pending','reason','sponsor_pending',
        'placement',v_placement,'benefits',v_benefits
      );
    end if;
  end if;

  -- These statuses are expected to clear after race/season locks or a
  -- competition-safe destination slot becomes available.
  if v_status in (
    'race_commitment_pending','season_transition_pending',
    'no_safe_higher_ai_slot','no_safe_regional_ai_reserve',
    'no_approved_higher_vacancy','no_safe_ai_slot',
    'no_higher_tier_capacity'
  ) then
    insert into private.saturn_converted_team_migration_jobs_v1(
      user_id,club_id,status,last_result,attempts,last_error,
      next_attempt_at,updated_at
    ) values (
      p_user_id,v_club.id,'pending',v_placement,1,null,
      now()+interval '30 minutes',now()
    )
    on conflict (user_id) do update
    set status='pending',last_result=excluded.last_result,
        attempts=private.saturn_converted_team_migration_jobs_v1.attempts+1,
        last_error=null,next_attempt_at=excluded.next_attempt_at,
        updated_at=now(),completed_at=null;

    return jsonb_build_object(
      'status','pending','reason',v_status,'placement',v_placement
    );
  end if;

  raise exception 'Guest team tier migration failed: %',coalesce(v_placement::text,'null');
end;
$function$;
revoke all on function private.saturn_process_converted_team_migration_v1(uuid)
  from public,anon,authenticated;

-- Email conversion finalizer: keep same UUID and run placement + benefits
-- in the same transaction as the conversion marker.
create or replace function public.saturn_finalize_test_account_email_conversion_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_auth record;
  v_trial record;
  v_migration jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required for conversion' using errcode='28000';
  end if;

  select t.user_id,t.club_id,t.converted_at,t.started_at,t.expires_at
    into v_trial
    from public.saturn_test_accounts_v1 t
    where t.user_id=v_uid for update;
  if not found then
    raise exception 'Original test-account lifecycle not found' using errcode='42501';
  end if;

  select u.id,u.email,u.email_confirmed_at,u.encrypted_password,u.is_anonymous
    into v_auth from auth.users u where u.id=v_uid;
  if not found or v_auth.is_anonymous is distinct from false
      or nullif(btrim(coalesce(v_auth.email,'')),'') is null
      or v_auth.email_confirmed_at is null
      or nullif(btrim(coalesce(v_auth.encrypted_password,'')),'') is null then
    raise exception 'Complete email verification and password setup on the original account first'
      using errcode='42501';
  end if;

  if not exists(
    select 1 from public.clubs c
    where c.id=v_trial.club_id and c.owner_user_id=v_uid
      and c.is_ai is false and c.club_type='main'
  ) or not exists (
    select 1 from public.club_memberships m
    where m.club_id=v_trial.club_id and m.user_id=v_uid and m.role='owner'
  ) then
    raise exception 'Original test team identity cannot be verified'
      using errcode='42501';
  end if;

  if v_trial.converted_at is null then
    update public.saturn_test_accounts_v1
    set converted_at=now()
    where user_id=v_uid and converted_at is null;
  end if;

  v_migration := private.saturn_process_converted_team_migration_v1(v_uid);

  return jsonb_build_object(
    'success',true,'user_id',v_uid,'club_id',v_trial.club_id,
    'converted',true,'premium_restarted',false,
    'tier_migration',v_migration
  );
end;
$function$;
revoke all on function public.saturn_finalize_test_account_email_conversion_v1()
  from public,anon,authenticated;
grant execute on function public.saturn_finalize_test_account_email_conversion_v1()
  to authenticated;

-- Google conversion finalizer: same UUID, canonical linked identity check.
create or replace function public.saturn_finalize_test_account_google_conversion_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_trial record;
  v_migration jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required for conversion' using errcode='28000';
  end if;

  select t.user_id,t.club_id,t.converted_at
  into v_trial
  from public.saturn_test_accounts_v1 t
  where t.user_id=v_uid
  for update;
  if not found then
    raise exception 'Original test-account lifecycle not found' using errcode='42501';
  end if;

  if not exists(
    select 1 from auth.users u
    where u.id=v_uid and u.is_anonymous is false
  ) or not exists (
    select 1 from auth.identities i
    where i.user_id=v_uid and i.provider='google'
  ) then
    raise exception 'Google identity was not linked to the original account'
      using errcode='42501';
  end if;

  if not exists(
    select 1 from public.clubs c
    where c.id=v_trial.club_id and c.owner_user_id=v_uid
      and c.club_type='main' and c.is_ai is false
  ) or not exists(
    select 1 from public.club_memberships m
    where m.club_id=v_trial.club_id and m.user_id=v_uid and m.role='owner'
  ) then
    raise exception 'Original team ownership could not be verified'
      using errcode='42501';
  end if;

  if v_trial.converted_at is null then
    update public.saturn_test_accounts_v1
    set converted_at=now()
    where user_id=v_uid and converted_at is null;
  end if;

  v_migration := private.saturn_process_converted_team_migration_v1(v_uid);

  return jsonb_build_object(
    'success',true,'user_id',v_uid,'club_id',v_trial.club_id,
    'converted',true,'provider','google','premium_restarted',false,
    'tier_migration',v_migration
  );
end;
$function$;
revoke all on function public.saturn_finalize_test_account_google_conversion_v1()
  from public,anon,authenticated;
grant execute on function public.saturn_finalize_test_account_google_conversion_v1()
  to authenticated;

-- Retry worker is private and intended only for the pg_cron owner. It
-- impersonates each already-verified owner only inside a transaction-local
-- JWT claim scope, then restores the previous claims.
create or replace function private.saturn_retry_pending_guest_tier_migrations_v1(
  p_limit integer default 50
)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_job record;
  v_old_sub text;
  v_old_role text;
  v_processed integer := 0;
begin
  if p_limit < 1 or p_limit > 200 then
    raise exception 'Retry batch limit must be between 1 and 200';
  end if;

  for v_job in
    select j.user_id
    from private.saturn_converted_team_migration_jobs_v1 j
    where j.status='pending' and j.next_attempt_at<=now()
    order by j.next_attempt_at,j.created_at
    limit p_limit
    for update skip locked
  loop
    v_old_sub := coalesce(current_setting('request.jwt.claim.sub',true),'');
    v_old_role := coalesce(current_setting('request.jwt.claim.role',true),'');
    begin
      perform set_config('request.jwt.claim.sub',v_job.user_id::text,true);
      perform set_config('request.jwt.claim.role','authenticated',true);
      perform private.saturn_process_converted_team_migration_v1(v_job.user_id);
      perform set_config('request.jwt.claim.sub',v_old_sub,true);
      perform set_config('request.jwt.claim.role',v_old_role,true);
      v_processed := v_processed+1;
    exception when others then
      perform set_config('request.jwt.claim.sub',v_old_sub,true);
      perform set_config('request.jwt.claim.role',v_old_role,true);
      update private.saturn_converted_team_migration_jobs_v1
      set attempts=attempts+1,
          last_error=sqlerrm,
          next_attempt_at=now()+least(interval '24 hours',
            interval '30 minutes' * power(2,least(attempts,5))::double precision),
          updated_at=now()
      where user_id=v_job.user_id;
      v_processed := v_processed+1;
    end;
  end loop;

  return v_processed;
end;
$function$;
revoke all on function private.saturn_retry_pending_guest_tier_migrations_v1(integer)
  from public,anon,authenticated;

-- One retry job; migration deployment is still separately gated by release approval.
-- Keep disposable fixtures without pg_cron installable; production already has it.
do $schedule$
declare
  v_jobid bigint;
begin
  if to_regclass('cron.job') is not null then
    execute 'select jobid from cron.job where jobname=$1 limit 1'
      into v_jobid using 'saturn_guest_tier_migration_retry_v1';
    if v_jobid is not null then
      execute 'select cron.unschedule($1)' using v_jobid;
    end if;
    execute 'select cron.schedule($1,$2,$3)'
      using 'saturn_guest_tier_migration_retry_v1',
            '*/30 * * * *',
            'select private.saturn_retry_pending_guest_tier_migrations_v1(50);';
  end if;
end;
$schedule$;
