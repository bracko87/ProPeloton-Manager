create or replace view private.daily_training_coverage_v1 as
with activity as (
 select activity_date,count(*) filter(where source='regular_training' and activity_type='training') as training_sessions,
 count(*) filter(where source='regular_training') as regular_activities,
 count(distinct rider_id) as active_riders
 from public.rider_daily_activity
 where activity_date >= public.get_current_game_date_date()-30
 group by activity_date
), plans as (
 select plan_date,count(*) filter(where status='planned') as unconsumed_plans,
 count(*) filter(where status='consumed') as consumed_plans
 from public.rider_regular_training_daily_plans
 where plan_date >= public.get_current_game_date_date()-30
 group by plan_date
)
select b.current_game_date-1 as activity_date,b.status as backlog_status,
 coalesce(a.training_sessions,0) as training_sessions,
 coalesce(a.regular_activities,0) as regular_activities,
 coalesce(a.active_riders,0) as active_riders,
 coalesce(p.unconsumed_plans,0) as unconsumed_plans,
 coalesce(p.consumed_plans,0) as consumed_plans,
 case when b.status='processed' and coalesce(a.regular_activities,0)=0
 then 'review_missing_regular_activity' else 'no_zero_activity_alert' end as diagnostic
from public.game_daily_tick_backlog_v1 b
left join activity a on a.activity_date=b.current_game_date-1
left join plans p on p.plan_date=b.current_game_date-1
where b.current_game_date between public.get_current_game_date_date()-29 and public.get_current_game_date_date();
revoke all on private.daily_training_coverage_v1 from public,anon,authenticated;
grant select on private.daily_training_coverage_v1 to service_role;
