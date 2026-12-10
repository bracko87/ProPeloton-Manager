CREATE OR REPLACE FUNCTION public.get_available_scout_staff_for_rider(p_rider_id uuid, p_requesting_user_id uuid)
 RETURNS TABLE(scout_staff_id uuid, scout_name text, role_type text, expertise integer, experience integer, potential integer, leadership integer, efficiency integer, loyalty integer, scouting_level integer, precision_score numeric, speed_score numeric, precision_tier text, estimated_duration_hours integer, free_reports_per_day integer, free_reports_used_today integer, free_reports_left_today integer, next_report_coin_cost integer, wallet_balance integer, on_active_course boolean, can_scout boolean, blocking_reason text, has_active_scouting_task boolean, active_scouting_task_label text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$declare
  v_club_id uuid;
  v_game_ts timestamp without time zone;
  v_game_date date;
begin
  if auth.uid() is null or auth.uid() is distinct from p_requesting_user_id then
    raise exception 'Scouting access denied.' using errcode = '42501';
  end if;

  v_club_id := public.resolve_main_club_id_for_user(p_requesting_user_id);
  v_game_ts := public.get_current_game_timestamp();
  v_game_date := v_game_ts::date;

  return query
  select
    cs.id::uuid,
    cs.staff_name::text,
    cs.role_type::text,
    cs.expertise::integer,
    cs.experience::integer,
    cs.potential::integer,
    cs.leadership::integer,
    cs.efficiency::integer,
    cs.loyalty::integer,
    coalesce(ci.scouting_level, 0)::integer,

    calc.precision_score::numeric,
    calc.speed_score::numeric,
    calc.precision_tier::text,
    calc.duration_hours::integer,

    1::integer,
    coalesce(sdu.free_reports_used, 0)::integer,
    greatest(0, 1 - coalesce(sdu.free_reports_used, 0))::integer,
    case when coalesce(sdu.free_reports_used, 0) >= 1 then 3 else 0 end::integer,
    coalesce(uw.balance, 0)::integer,

    exists (
      select 1
      from public.staff_courses sc
      where sc.staff_id = cs.id
        and sc.status = 'active'
    )::boolean,

    case
      when busy.task_id is not null then false
      when exists (
        select 1
        from public.staff_courses sc
        where sc.staff_id = cs.id
          and sc.status = 'active'
      ) then false
      else true
    end::boolean,

    case
      when busy.task_id is not null then 'Selected scout is already assigned to another scouting task.'
      when exists (
        select 1
        from public.staff_courses sc
        where sc.staff_id = cs.id
          and sc.status = 'active'
      ) then 'This scout is currently on an active course.'
      else null
    end::text,

    (busy.task_id is not null)::boolean,

    case
      when busy.task_id is null then null
      else (
        'Scouting rider: ' ||
        coalesce(busy.rider_name, 'Unknown rider') ||
        ' • Completes: Season ' ||
        public.season_from_game_date(busy.completes_at_game_ts::date)::text ||
        ' - ' ||
        to_char(busy.completes_at_game_ts, 'Mon DD HH24:MI')
      )
    end::text

  from public.club_staff cs
  left join public.club_infrastructure ci
    on ci.club_id = cs.club_id
  left join public.staff_scout_daily_usage sdu
    on sdu.club_id = cs.club_id
   and sdu.staff_id = cs.id
   and sdu.game_date = v_game_date
  left join public.user_wallets uw
    on uw.user_id = p_requesting_user_id
  cross join lateral public.calculate_scout_precision_and_duration(
    cs.expertise,
    cs.experience,
    cs.potential,
    cs.leadership,
    (least(100, cs.efficiency + public.team_policy_staff_quality_bonus_v1(v_club_id)))::integer, cs.loyalty,
    coalesce(ci.scouting_level, 0)
  ) calc
  left join lateral (
    select
      rst.id as task_id,
      rst.completes_at_game_ts,
      coalesce(
        nullif(r.display_name, ''),
        trim(concat_ws(' ', r.first_name, r.last_name))
      )::text as rider_name
    from public.rider_scout_tasks rst
    left join public.riders r
      on r.id = rst.rider_id
    where rst.scout_staff_id = cs.id
      and rst.status in ('queued', 'in_progress')
    order by rst.completes_at_game_ts asc
    limit 1
  ) busy on true
  where cs.club_id = v_club_id
    and cs.role_type = 'scout_analyst'
    and cs.is_active = true
  order by cs.staff_name asc;
end;$function$;

CREATE OR REPLACE FUNCTION public.start_rider_scout_task_v1(p_rider_id uuid, p_scout_staff_id uuid, p_requesting_user_id uuid)
 RETURNS TABLE(task_id uuid, task_status text, club_id uuid, rider_id uuid, scout_staff_id uuid, scout_name text, precision_score numeric, precision_tier text, duration_hours integer, is_paid boolean, coin_cost integer, free_reports_used_before integer, free_reports_left_after integer, wallet_balance_after integer, started_at_game_ts timestamp without time zone, completes_at_game_ts timestamp without time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$declare
  v_club_id uuid;
  v_game_ts timestamp without time zone;
  v_game_date date;
  v_scouting_level integer;
  v_scout record;
  v_usage record;
  v_existing_task record;
  v_precision record;
  v_is_paid boolean;
  v_coin_cost integer;
  v_wallet_balance integer;
  v_task_id uuid;
  v_system_key text;
begin
  if auth.uid() is null or auth.uid() is distinct from p_requesting_user_id then
    raise exception 'Scouting access denied.' using errcode = '42501';
  end if;

  v_club_id := public.resolve_main_club_id_for_user(p_requesting_user_id);

  if v_club_id is null then
    raise exception 'Main club not found.';
  end if;

  -- do not allow scouting your own rider
  if exists (
    select 1
    from public.club_riders cr
    where cr.club_id = v_club_id
      and cr.rider_id = p_rider_id
  ) then
    raise exception 'Own riders cannot be scouted from the external scouting flow.';
  end if;

  select public.get_current_game_timestamp() at time zone 'UTC'
  into v_game_ts;

  if v_game_ts is null then
    raise exception 'Current game state could not be resolved.';
  end if;

  v_game_date := v_game_ts::date;

  -- open task already exists for this rider = blocker
  select
    rst.id,
    rst.status,
    rst.club_id,
    rst.rider_id,
    rst.scout_staff_id,
    cs.staff_name as scout_name,
    rst.precision_score,
    rst.precision_tier,
    rst.duration_hours,
    rst.is_paid,
    rst.coin_cost,
    rst.free_reports_used_before,
    rst.started_at_game_ts,
    rst.completes_at_game_ts
  into v_existing_task
  from public.rider_scout_tasks rst
  join public.club_staff cs
    on cs.id = rst.scout_staff_id
  where rst.club_id = v_club_id
    and rst.rider_id = p_rider_id
    and rst.status in ('queued', 'in_progress')
  order by rst.created_at desc
  limit 1;

  if found then
    raise exception 'An open scouting task already exists for this rider.';
  end if;

  select ci.scouting_level
  into v_scouting_level
  from public.club_infrastructure ci
  where ci.club_id = v_club_id
  limit 1;

  select
    cs.id,
    cs.staff_name,
    cs.role_type,
    cs.is_active,
    cs.expertise,
    cs.experience,
    cs.potential,
    cs.leadership,
    cs.efficiency,
    cs.loyalty,
    exists (
      select 1
      from public.staff_courses sc
      where sc.staff_id = cs.id
        and sc.status = 'active'
    ) as on_active_course
  into v_scout
  from public.club_staff cs
  where cs.id = p_scout_staff_id
    and cs.club_id = v_club_id
    and cs.role_type = 'scout_analyst'
  limit 1;

  if not found then
    raise exception 'Selected scout is not available for your club.';
  end if;

  if coalesce(v_scout.is_active, false) = false then
    raise exception 'Selected scout is not active.';
  end if;

  if v_scout.on_active_course then
    raise exception 'Selected scout is currently on an active course.';
  end if;

  -- one active scouting task per scout
  if exists (
    select 1
    from public.rider_scout_tasks rst
    where rst.scout_staff_id = p_scout_staff_id
      and rst.status in ('queued', 'in_progress')
  ) then
    raise exception 'Selected scout is already assigned to another scouting task.';
  end if;

  -- ensure daily usage row exists
  insert into public.staff_scout_daily_usage (
    club_id,
    staff_id,
    game_date,
    free_reports_used,
    paid_reports_used
  )
  values (
    v_club_id,
    p_scout_staff_id,
    v_game_date,
    0,
    0
  )
  on conflict do nothing;

  select *
  into v_usage
  from public.staff_scout_daily_usage sdu
  where sdu.club_id = v_club_id
    and sdu.staff_id = p_scout_staff_id
    and sdu.game_date = v_game_date
  for update;

  v_is_paid := coalesce(v_usage.free_reports_used, 0) >= 1;
  v_coin_cost := case when v_is_paid then 3 else 0 end;

  if v_is_paid then
    insert into public.user_wallets (user_id, balance)
    values (p_requesting_user_id, 0)
    on conflict (user_id) do nothing;

    select uw.balance
    into v_wallet_balance
    from public.user_wallets uw
    where uw.user_id = p_requesting_user_id
    for update;

    v_wallet_balance := coalesce(v_wallet_balance, 0);

    if v_wallet_balance < v_coin_cost then
      raise exception 'You are out of free scouting for today and do not have enough coins for another report.';
    end if;
  else
    select coalesce(uw.balance, 0)
    into v_wallet_balance
    from public.user_wallets uw
    where uw.user_id = p_requesting_user_id
    limit 1;

    v_wallet_balance := coalesce(v_wallet_balance, 0);
  end if;

  select *
  into v_precision
  from public.calculate_scout_precision_and_duration(
    v_scout.expertise,
    v_scout.experience,
    v_scout.potential,
    v_scout.leadership,
    (least(100, v_scout.efficiency + public.team_policy_staff_quality_bonus_v1(v_club_id)))::integer, v_scout.loyalty,
    v_scouting_level
  );

  insert into public.rider_scout_tasks (
    club_id,
    rider_id,
    scout_staff_id,
    created_by_user_id,
    status,
    precision_score,
    precision_tier,
    duration_hours,
    is_paid,
    coin_cost,
    free_reports_used_before,
    started_at_game_ts,
    completes_at_game_ts,
    metadata
  )
  values (
    v_club_id,
    p_rider_id,
    p_scout_staff_id,
    p_requesting_user_id,
    'queued',
    v_precision.precision_score,
    v_precision.precision_tier,
    v_precision.duration_hours,
    v_is_paid,
    v_coin_cost,
    coalesce(v_usage.free_reports_used, 0),
    v_game_ts,
    v_game_ts + make_interval(hours => v_precision.duration_hours),
    jsonb_build_object(
      'scouting_level', coalesce(v_scouting_level, 0),
      'requested_by_user_id', p_requesting_user_id
    )
  )
  returning id
  into v_task_id;

  -- increment daily usage counters
  update public.staff_scout_daily_usage sdu
  set
    free_reports_used = sdu.free_reports_used + case when v_coin_cost = 0 then 1 else 0 end,
    paid_reports_used = sdu.paid_reports_used + case when v_coin_cost > 0 then 1 else 0 end,
    updated_at = now()
  where sdu.club_id = v_club_id
    and sdu.staff_id = p_scout_staff_id
    and sdu.game_date = v_game_date;

  if v_is_paid then
    v_system_key := format(
      'scout_paid_task_%s',
      v_task_id::text
    );

    insert into public.user_coin_ledger (
      user_id,
      delta,
      reason,
      payload_json,
      created_at
    )
    values (
      p_requesting_user_id,
      -v_coin_cost,
      'scout_report_extra',
      jsonb_build_object(
        'system_key', v_system_key,
        'task_id', v_task_id,
        'rider_id', p_rider_id,
        'scout_staff_id', p_scout_staff_id,
        'club_id', v_club_id,
        'cost', v_coin_cost
      ),
      now()
    );

    update public.user_wallets
    set balance = balance - v_coin_cost
    where user_id = p_requesting_user_id;

    v_wallet_balance := v_wallet_balance - v_coin_cost;
  end if;

  return query
  select
    v_task_id,
    'queued',
    v_club_id,
    p_rider_id,
    p_scout_staff_id,
    v_scout.staff_name,
    v_precision.precision_score,
    v_precision.precision_tier,
    v_precision.duration_hours,
    v_is_paid,
    v_coin_cost,
    coalesce(v_usage.free_reports_used, 0),
    greatest(0, 1 - (coalesce(v_usage.free_reports_used, 0) + case when v_is_paid then 0 else 1 end)),
    coalesce(v_wallet_balance, 0),
    v_game_ts,
    v_game_ts + make_interval(hours => v_precision.duration_hours);
end;$function$;
REVOKE EXECUTE ON FUNCTION public.get_available_scout_staff_for_rider(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_available_scout_staff_for_rider(uuid,uuid) TO authenticated;
NOTIFY pgrst, 'reload schema';
