-- Preview only: these are candidate earned values, not verified unpaid credits.
-- Never use this output alone to authorize replay.
with obsolete_weeks as (
 select l.week_start_date,l.week_end_date
 from public.weekly_rider_development_log l
 join public.season_transition_timeline_history_v1 t
   on t.closed_at is null and l.processed_at<t.opened_at
 where l.week_start_date>=t.opened_game_date
   and l.week_end_date<public.get_current_game_date_date()
   and not exists (
     select 1 from public.rider_weekly_skill_changes s
     where s.week_start_date=l.week_start_date and s.week_end_date=l.week_end_date
   )
), candidate as (
 select w.week_start_date,w.week_end_date,a.rider_id,a.source,
 coalesce(a.metadata->>'focus_code',a.metadata->>'camp_type','general') as focus,
 case when a.source='regular_training' then
 coalesce((a.metadata->>'development_value_base')::numeric,
 case a.intensity when 'light' then .004 when 'hard' then .010 else .007 end)
 *coalesce((a.metadata->>'weather_modifier')::numeric,1)
 *coalesce((a.metadata->>'availability_modifier')::numeric,1)
 else coalesce((a.metadata->>'development_value_base')::numeric,.080)
 *coalesce((a.metadata->>'training_modifier')::numeric,1)
 *case when coalesce((a.metadata->>'missed_day')::boolean,false) then 0 else 1 end
 end as earned
 from obsolete_weeks w join public.rider_daily_activity a
 on a.activity_date between w.week_start_date and w.week_end_date
 join public.riders r on r.id=a.rider_id
 where ((a.source='regular_training' and a.activity_type='training')
 or (a.source='training_camp' and a.activity_type='training_camp'))
 and coalesce((a.metadata->>'development_eligible')::boolean,true)
)
select week_start_date,week_end_date,source,focus,count(*) as sessions,
 count(distinct rider_id) as riders,round(sum(earned),6) as candidate_earned
from candidate group by 1,2,3,4 order by 1,3,4;
