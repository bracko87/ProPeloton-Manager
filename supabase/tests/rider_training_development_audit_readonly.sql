-- Read-only baseline; no replay, no mutations.
select week_start_date, week_end_date, processed_at
from public.weekly_rider_development_log
where week_end_date between date '2000-01-01' and date '2000-01-23'
order by week_end_date;

select activity_date, source, count(*) as recorded,
 count(*) filter (where metadata->>'development_eligible'='true') as eligible
from public.rider_daily_activity
where activity_date between date '2000-01-01' and date '2000-01-25'
group by activity_date,source order by activity_date,source;

select week_start_date,week_end_date,count(*) as recorded_changes
from public.rider_weekly_skill_changes
where week_end_date between date '2000-01-01' and date '2000-01-23'
group by week_start_date,week_end_date;

select count(*) as bank_rows,count(distinct rider_id) as riders_with_bank,
sum(progress_points) as net_bank_points
from public.rider_attribute_progress_bank;

select current_game_date,status,
payload->>'forward_core_daily_ok' as forward_core_daily_ok,
payload->>'process_daily_tick_ok' as process_daily_tick_ok
from public.game_daily_tick_backlog_v1
where current_game_date between date '2000-01-19' and date '2000-01-25'
order by current_game_date;
