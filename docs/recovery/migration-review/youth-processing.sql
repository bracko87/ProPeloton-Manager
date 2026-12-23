-- Migration candidate only. Compare against target definitions before deployment.
CREATE OR REPLACE FUNCTION private.fill_youth_race_field_v2(p_race_id uuid, p_game_date date, p_final_fill boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  r public.youth_races%rowtype;
  x record;
  current_count integer:=0;
  v_target integer:=6;
  e_id uuid;
  requested_strategy text:='balanced';
begin
  select * into r
  from public.youth_races
  where id=p_race_id
  for update;

  if r.id is null or r.status<>'scheduled' or r.race_date<=p_game_date then
    return jsonb_build_object('race_id',p_race_id,'reason','not_open');
  end if;

  v_target:=least(
    coalesce(r.team_limit,20),
    greatest(
      6,
      coalesce(
        r.target_teams,
        private.youth_race_target_teams_v10(r.id,r.competition_class)
      )
    )
  );

  select count(*)::integer
  into current_count
  from public.youth_race_entries e
  where e.race_id=r.id
    and e.status in ('entered','completed');

  if current_count>=v_target then
    return jsonb_build_object(
      'race_id',r.id,
      'teams',current_count,
      'target_teams',v_target,
      'team_limit',coalesce(r.team_limit,20),
      'target_met',true
    );
  end if;

  for x in
    select
      a.id academy_id,
      c.country_code,
      m.competition_class membership_class,
      coalesce(mc.monthly_starts,0) monthly_starts
    from public.youth_academies a
    join public.clubs c on c.id=a.club_id
    left join public.youth_academy_competition_memberships m
      on m.academy_id=a.id and m.season_number=r.season_number
    left join (
      select me.academy_id,count(*)::integer as monthly_starts,
        count(*) filter (where mr.competition_class=r.competition_class and mr.id<>r.id) as class_starts
      from public.youth_race_entries me join public.youth_races mr on mr.id=me.race_id
      where me.status in ('entered','completed') and mr.season_number=r.season_number
        and extract(month from mr.race_date)=extract(month from r.race_date)
      group by me.academy_id
    ) mc on mc.academy_id=a.id
    where a.is_active
      and a.is_ai
      and c.deleted_at is null
      -- Same class/month limits as the AI plan and final entry validation.
      and coalesce(mc.class_starts,0) < case r.competition_class when 'world' then 6 when 'continental' then 10 else 6 end
      -- Do not automatically re-enter AI teams with withdrawn entries.
      and not exists(
        select 1
        from public.youth_race_entries e
        where e.race_id=r.id
          and e.academy_id=a.id
      )
    order by
      case
        when private.youth_regional_division_for_country_v1(c.country_code)=
             private.youth_regional_division_for_country_v1(r.host_country_code)
        then 0 else 1
      end,
      case
        when private.youth_continental_division_for_country_v1(c.country_code)=
             private.youth_continental_division_for_country_v1(r.host_country_code)
        then 0 else 1
      end,
      case when m.competition_class=r.competition_class then 0 else 1 end,
      monthly_starts,
      private.youth_academy_strength_v1(a.id) desc,
      a.id
  loop
    exit when current_count>=v_target;

    -- Preserve sorted candidate priority, but don't evaluate eligibility for
    -- hundreds of unused academies just to pick the next few AI entrants.
    -- Sorting keys are unchanged. The same three-rider test happens here.
    if (
      select count(*)
      from (
        select 1
        from public.youth_riders yr
        where yr.academy_id=x.academy_id
          and yr.status='academy'
          and private.youth_rider_available_for_race_v1(yr.id,r.id)
        limit 3
      ) first_three_available
    )<3 then
      continue;
    end if;

    insert into public.youth_race_invitations(
      race_id,academy_id,invitation_type,status,invited_on,response_deadline,
      priority_score,metadata
    )
    values(
      r.id,x.academy_id,'wildcard','pending',
      p_game_date,r.race_date-7,500,
      jsonb_build_object(
        'source','ai_variable_field_filler_v10',
        'target_teams',v_target
      )
    )
    on conflict(race_id,academy_id) do update
    set
      status=case
        when public.youth_race_invitations.status='accepted'
          then 'accepted'
        else 'pending'
      end,
      response_deadline=excluded.response_deadline,
      metadata=coalesce(public.youth_race_invitations.metadata,'{}'::jsonb)
        ||excluded.metadata,
      updated_at=now();

    perform private.ensure_youth_monthly_race_plan_v1(
      x.academy_id,r.season_number,extract(month from r.race_date)::integer
    );

    update public.youth_monthly_race_plans p
    set
      world_race_limit=6,
      continental_race_limit=10,
      regional_race_limit=6,
      max_monthly_cost=greatest(p.max_monthly_cost,250000),
      approved=true,
      approved_at=coalesce(p.approved_at,now())
    where p.academy_id=x.academy_id
      and p.season_number=r.season_number
      and p.month_number=extract(month from r.race_date)::integer;

    update public.youth_academy_season_budgets b
    set season_budget=greatest(b.season_budget,2000000),updated_at=now()
    where b.academy_id=x.academy_id
      and b.season_number=r.season_number;

    begin
      e_id:=private.enter_youth_race_v1(
        x.academy_id,r.id,'ai_head_coach',requested_strategy
      );
      if e_id is not null then
        current_count:=current_count+1;
      end if;
    exception when others then
      update public.youth_race_invitations
      set
        metadata=coalesce(metadata,'{}'::jsonb)||
          jsonb_build_object('fill_error',sqlerrm),
        updated_at=now()
      where race_id=r.id and academy_id=x.academy_id;
    end;
  end loop;

  return jsonb_build_object(
    'race_id',r.id,
    'teams',current_count,
    'target_teams',v_target,
    'team_limit',coalesce(r.team_limit,20),
    'target_met',current_count>=v_target
  );
end;
$function$
;


CREATE OR REPLACE FUNCTION public.process_youth_team_allocations_v2(p_game_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  gd date:=coalesce(p_game_date,public.get_current_game_date_date());
  x record;
  n integer:=0;
  f integer:=0;
  staff_applications integer:=0;
  decision_result jsonb;
  ts timestamptz;
  timings jsonb := '{}'::jsonb;
  runtime_ms numeric := 0;
  field_ms numeric := 0;
begin
  ts:=clock_timestamp();
  perform public.sync_youth_scheduled_race_invitations_v2(
    public.get_current_season_number()
  );
  timings:=timings || jsonb_build_object('sync',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  staff_applications:=private.submit_due_youth_staff_applications_v1(gd);
  timings:=timings || jsonb_build_object('staff',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  decision_result:=private.resolve_due_youth_race_applications_v8(gd);
  timings:=timings || jsonb_build_object('decisions',round(extract(epoch from clock_timestamp()-ts)*1000,2));
  ts:=clock_timestamp();
  perform private.fill_due_youth_lineups_v1(gd);
  timings:=timings || jsonb_build_object('lineups',round(extract(epoch from clock_timestamp()-ts)*1000,2));

  for x in
    select id,race_date
    from public.youth_races
    where status='scheduled'
      and race_date>gd
      and race_date<=gd+14
    order by race_date,id
  loop
    ts:=clock_timestamp();
    perform private.ensure_youth_race_runtime_v1(x.id);
    runtime_ms:=runtime_ms+extract(epoch from clock_timestamp()-ts)*1000;
    if x.race_date<=gd+7 then
      -- resolve_due_youth_race_applications_v8 already filled this field
      -- after applying all manager/staff decisions. Do not repeat the full
      -- AI candidate scan for the same race in this daily transaction.
      f:=f+1;
    else
      -- Prepare the outer 8-14-day horizon once, without final-fill rules.
    ts:=clock_timestamp();
      perform private.fill_youth_race_field_v2(x.id,gd,false);
    field_ms:=field_ms+extract(epoch from clock_timestamp()-ts)*1000;
    end if;
    n:=n+1;
  end loop;

  return jsonb_build_object(
    'subprocessor_timings_ms',timings || jsonb_build_object('runtime',round(runtime_ms,2),'outer_field',round(field_ms,2)),
    'game_date',gd,
    'application_window_days',150,
    'allocation_window_days',14,
    'decision_days_before_race',7,
    'field_target_minimum',6,
    'field_target_maximum',20,
    'staff_applications',staff_applications,
    'application_decisions',decision_result,
    'races_processed',n,
    'final_decision_window_races',f
  );
end;
$function$
;


CREATE OR REPLACE FUNCTION public.run_hourly_game_processors_v1(p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current record;
  v_run_id uuid;
  v_processor_key text;

  v_overdue_completion_result jsonb;
  v_team_list_announcement_result jsonb;
  v_race_day_result jsonb;
  v_youth_race_runtime_result jsonb;
  v_youth_allocation_result jsonb;
  v_youth_health_result jsonb;
  v_final_result jsonb;
  v_measure_start timestamptz;
  v_timings jsonb := '{}'::jsonb;
begin
  select *
  into v_current
  from public.get_current_game_clock_v1()
  limit 1;

  if not found then
    return jsonb_build_object(
      'success', false,
      'error', 'current_game_clock_not_found'
    );
  end if;

  if p_force then
    v_processor_key := concat(
      'hourly_game_processors_force_',
      replace(gen_random_uuid()::text, '-', '')
    );

    insert into public.hourly_game_processor_runs (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number,
      started_at
    )
    values (
      v_processor_key,
      v_current.season_number,
      v_current.month_number,
      v_current.day_number,
      v_current.hour_number,
      v_current.minute_number,
      now()
    )
    returning id into v_run_id;
  else
    v_processor_key := 'hourly_game_processors';

    insert into public.hourly_game_processor_runs (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number,
      started_at
    )
    values (
      v_processor_key,
      v_current.season_number,
      v_current.month_number,
      v_current.day_number,
      v_current.hour_number,
      v_current.minute_number,
      now()
    )
    on conflict (
      processor_key,
      season_number,
      month_number,
      day_number,
      hour_number,
      minute_number
    )
    do nothing
    returning id into v_run_id;

    if v_run_id is null then
      return jsonb_build_object(
        'success', true,
        'skipped', true,
        'reason', 'already_processed_for_this_game_hour',
        'current_game_time_label', v_current.game_time_label
      );
    end if;
  end if;

  begin
    v_measure_start := clock_timestamp();
    select public.complete_overdue_races_by_date_v2()
    into v_overdue_completion_result;
    v_timings := v_timings || jsonb_build_object('overdue_completion', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_team_list_announcements_v1()
    into v_team_list_announcement_result;
    v_timings := v_timings || jsonb_build_object('team_list', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_race_days_v1()
    into v_race_day_result;
    v_timings := v_timings || jsonb_build_object('race_day', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_youth_team_allocations_v2(
      public.get_current_game_date_date()
    )
    into v_youth_allocation_result;
    v_timings := v_timings || jsonb_build_object('youth_allocation', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.process_due_youth_race_runtime_v2(
      public.get_current_game_timestamp()::timestamp without time zone
    )
    into v_youth_race_runtime_result;
    v_timings := v_timings || jsonb_build_object('youth_runtime', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_measure_start := clock_timestamp();
    select public.monitor_youth_competition_health_v1()
    into v_youth_health_result;
    v_timings := v_timings || jsonb_build_object('youth_health', round(extract(epoch from (clock_timestamp()-v_measure_start))*1000, 2));

    v_final_result := jsonb_build_object(
      'success', true,
      'skipped', false,
      'force', p_force,
      'processor_timings_ms', v_timings,
      'processor_key', v_processor_key,
      'current_game_date', v_current.game_date_display,
      'current_game_time_label', v_current.game_time_label,
      'overdue_completion_result', v_overdue_completion_result,
      'team_list_announcement_result', v_team_list_announcement_result,
      'race_day_result', v_race_day_result,
      'youth_team_allocation_result', v_youth_allocation_result,
      'youth_race_runtime_result', v_youth_race_runtime_result,
      'youth_competition_health_result', v_youth_health_result
    );

    update public.hourly_game_processor_runs
    set
      finished_at = now(),
      success = true,
      result = v_final_result
    where id = v_run_id;

    return v_final_result;

  exception when others then
    update public.hourly_game_processor_runs
    set
      finished_at = now(),
      success = false,
      error_message = sqlerrm
    where id = v_run_id;

    return jsonb_build_object(
      'success', false,
      'error', sqlerrm,
      'processor_key', v_processor_key,
      'current_game_time_label', v_current.game_time_label
    );
  end;
end;
$function$
;


CREATE OR REPLACE FUNCTION public.sync_youth_scheduled_race_invitations_v2(p_season integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
  s integer:=coalesce(p_season,public.get_current_season_number(),1);
  gd date:=public.get_current_game_date_date();
  ins_count integer:=0;
begin
  perform public.ensure_youth_competition_memberships_v1(s);

  update public.youth_races r
  set
    division_code=case
      when r.competition_class='world' then 'WORLD'
      when r.competition_class='continental'
        then private.youth_continental_division_for_country_v1(r.host_country_code)
      else private.youth_regional_division_for_country_v1(r.host_country_code)
    end,
    team_limit=20,
    min_teams=6,
    target_teams=private.youth_race_target_teams_v10(r.id,r.competition_class),
    entry_cost=500,
    invitation_response_deadline=r.race_date-7,
    updated_at=now()
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd
    and (r.division_code,r.team_limit,r.min_teams,r.target_teams,r.entry_cost,r.invitation_response_deadline) is distinct from (
      case when r.competition_class='world' then 'WORLD' when r.competition_class='continental' then private.youth_continental_division_for_country_v1(r.host_country_code) else private.youth_regional_division_for_country_v1(r.host_country_code) end,
      20,6,private.youth_race_target_teams_v10(r.id,r.competition_class),500,r.race_date-7);

  insert into public.youth_race_invitations(
    race_id,academy_id,invitation_type,status,invited_on,response_deadline,
    priority_score,metadata
  )
  select
    r.id,a.id,
    case
      when r.competition_class='regional' then 'regional_local'
      else 'wildcard'
    end,
    'pending',
    gd,
    r.race_date-7,
    1000,
    jsonb_build_object(
      'source','human_open_application_window_v8',
      'application_opens_on',r.race_date-150,
      'application_decision_on',r.race_date-7
    )
  from public.youth_races r
  join public.youth_academies a
    on a.is_active and not a.is_ai
  join public.clubs c
    on c.id=a.club_id and c.deleted_at is null
  where r.season_number=s
    and r.status='scheduled'
    and r.race_date>gd+7
    and r.race_date<=gd+150
    and (
      r.competition_class in ('world','continental')
      or private.youth_regional_division_for_country_v1(c.country_code)=r.division_code
    )
  on conflict(race_id,academy_id) do nothing;
  get diagnostics ins_count=row_count;

  return jsonb_build_object(
    'season_number',s,
    'invitations_added',ins_count,
    'application_window_days',150,
    'decision_days_before_race',7
  );
end;
$function$
;

