-- No historical replay at installation. Archive stale markers only when
-- the ordinary weekly processor requests that exact completed window.
create table if not exists private.weekly_development_obsolete_log_v1 (
  timeline_id uuid not null,
  week_start_date date not null,
  week_end_date date not null,
  processed_at timestamptz not null,
  archived_at timestamptz not null default now(),
  primary key(timeline_id,week_start_date,week_end_date,processed_at)
);
revoke all on private.weekly_development_obsolete_log_v1 from public,anon,authenticated;

do $migration$
declare
  src text;
  needle text := '  if exists (';
  replacement text;
begin
  select pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) into src;
  if strpos(src,'weekly_development_timeline_guard_v1')>0 then return; end if;
  if src is null or strpos(src,'weekly_development_guard_v1')=0
     or (length(src)-length(replace(src,needle,'')))/length(needle)<>1 then
    raise exception 'Unexpected weekly development guard baseline';
  end if;
  replacement := '  -- weekly_development_timeline_guard_v1
  if exists (
    select 1 from public.season_transition_timeline_history_v1 t
    join public.weekly_rider_development_log l on l.processed_at<t.opened_at
    where t.closed_at is null and l.week_start_date=p_week_start
      and l.week_end_date=p_week_end
  ) then
    if (select count(*) from public.season_transition_timeline_history_v1 where closed_at is null)<>1
       or exists(select 1 from public.rider_weekly_skill_changes
                 where week_start_date=p_week_start and week_end_date=p_week_end) then
      raise exception ''Ambiguous obsolete weekly development marker; manual review required'';
    end if;
    insert into private.weekly_development_obsolete_log_v1
      (timeline_id,week_start_date,week_end_date,processed_at)
    select t.timeline_id,l.week_start_date,l.week_end_date,l.processed_at
    from public.weekly_rider_development_log l
    cross join public.season_transition_timeline_history_v1 t
    where t.closed_at is null and l.processed_at<t.opened_at
      and l.week_start_date=p_week_start and l.week_end_date=p_week_end
    on conflict do nothing;
    delete from public.weekly_rider_development_log l
    using public.season_transition_timeline_history_v1 t
    where t.closed_at is null and l.processed_at<t.opened_at
      and l.week_start_date=p_week_start and l.week_end_date=p_week_end;
  end if;

  if exists (';
  execute replace(src,needle,replacement);
end
$migration$;
