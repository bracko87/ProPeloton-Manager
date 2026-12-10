-- Complete scouting reports independently of page visits and the clock-only tick.
select cron.schedule(
  'ppm-rider-scout-completion-v1',
  '* * * * *',
  $job$
  select case when
    exists (select 1 from public.game_state where id=true and not is_paused)
    and exists (select 1 from public.game_clock_config where id=true and not is_paused)
    and exists (select 1 from public.rider_scout_tasks where status in ('queued','in_progress') and completes_at_game_ts <= public.get_current_game_timestamp() at time zone 'UTC')
  then public.complete_due_rider_scout_tasks() else 0 end;
  $job$
);
