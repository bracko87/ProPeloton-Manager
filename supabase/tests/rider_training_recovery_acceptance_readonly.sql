-- Read-only preflight. A PASS is not authorization to replay.
with timeline as (
 select count(*) as n,min(opened_at) as opened_at
 from public.season_transition_timeline_history_v1 where closed_at is null
), windows as (
 select l.*,t.opened_at
 from public.weekly_rider_development_log l cross join timeline t
 where l.week_start_date in (date '2000-01-03',date '2000-01-10',date '2000-01-17')
)
select 'single active timeline' as check_name,
 case when n=1 then 'PASS' else 'BLOCK' end as status from timeline
union all
select 'three obsolete completion markers',
 case when count(*)=3 and bool_and(processed_at<opened_at) then 'PASS' else 'BLOCK' end from windows
union all
select 'no conflicting weekly skill history',
 case when count(*)=0 then 'PASS' else 'BLOCK' end
 from public.rider_weekly_skill_changes where week_end_date between date '2000-01-09' and date '2000-01-23'
union all
select 'all recovery windows completed',
 case when public.get_current_game_date_date()>date '2000-01-23' then 'PASS' else 'BLOCK' end;
