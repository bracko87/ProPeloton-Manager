-- Explicit service-role invocation only; installation does not replay anything.
create or replace function public.recover_missing_training_week_v1(p_week_start date)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,private as $$
declare
  t record;
  g record;
  d date := p_week_start+6;
  n integer := 0;
  total numeric := 0;
begin
  perform pg_advisory_xact_lock(hashtextextended('weekly_rider_development',0));
  if p_week_start is null or p_week_start not in (date '2000-01-03',date '2000-01-10',date '2000-01-17') then
    raise exception 'Window not authorized for this recovery';
  end if;
  select * into strict t from public.season_transition_timeline_history_v1 where closed_at is null;
  if t.timeline_id <> '6080c5c5-0ba2-4767-a5bd-3f0de7866135'::uuid or d>=public.get_current_game_date_date() then
    raise exception 'Unexpected timeline or incomplete week';
  end if;
  if exists(select 1 from public.rider_weekly_skill_changes where week_start_date=p_week_start and week_end_date=d)
    or not exists(select 1 from public.weekly_rider_development_log where week_start_date=p_week_start and week_end_date=d and processed_at<t.opened_at) then
    raise exception 'Already processed or missing obsolete marker';
  end if;
  for g in
    select a.rider_id,coalesce(a.metadata->>'focus_code',a.metadata->>'camp_type','general') as focus,
      sum(case when a.source='regular_training' then
      coalesce((a.metadata->>'development_value_base')::numeric,case a.intensity when 'light' then .004 when 'hard' then .010 else .007 end)
      *coalesce((a.metadata->>'weather_modifier')::numeric,1)
      *coalesce((a.metadata->>'availability_modifier')::numeric,1)
      else coalesce((a.metadata->>'development_value_base')::numeric,.080)
      *coalesce((a.metadata->>'training_modifier')::numeric,1)
      *case when coalesce((a.metadata->>'missed_day')::boolean,false) then 0 else 1 end end) as earned
    from public.rider_daily_activity a join public.riders r on r.id=a.rider_id
    where a.activity_date between p_week_start and d
      and ((a.source='regular_training' and a.activity_type='training') or (a.source='training_camp' and a.activity_type='training_camp'))
      and coalesce((a.metadata->>'development_eligible')::boolean,true)
    group by 1,2
  loop
    if g.earned<0 then raise exception 'Unexpected negative training value'; end if;
    perform public.apply_focus_progress(g.rider_id,g.focus,g.earned);
    n:=n+1; total:=total+g.earned;
  end loop;
  if n=0 then raise exception 'No recoverable training'; end if;
  insert into private.weekly_development_obsolete_log_v1(timeline_id,week_start_date,week_end_date,processed_at)
    select t.timeline_id,week_start_date,week_end_date,processed_at from public.weekly_rider_development_log
    where week_start_date=p_week_start and week_end_date=d;
  update public.weekly_rider_development_log set processed_at=now() where week_start_date=p_week_start and week_end_date=d;
  return jsonb_build_object('week_start',p_week_start,'groups',n,'credited_development',total,'settlement','normal Monday settlement');
end $$;
revoke all on function public.recover_missing_training_week_v1(date) from public,anon,authenticated;
grant execute on function public.recover_missing_training_week_v1(date) to service_role;
