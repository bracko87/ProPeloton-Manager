-- Local review candidate; install after backend candidate.
begin;
create or replace function public.get_rider_weekly_training_report_v1(p_club_id uuid,p_rider_id uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$
declare
 w record;
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
 or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
   raise exception 'Access denied' using errcode='42501';
 end if;
 select s.week_start_date,s.week_end_date,s.source_summary into w
 from public.rider_weekly_skill_changes s
 where s.rider_id=p_rider_id and s.attribute_code='__summary__'
 and s.week_start_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-7
 and s.week_end_date=date_trunc('week',public.get_current_game_date_date()::timestamp)::date-1
 and s.source_summary ? 'training_only_progress_v1'
 order by s.processed_at desc limit 1;
 if not found then return null; end if;
 return jsonb_build_object(
 'week_start',w.week_start_date,'week_end',w.week_end_date,
 'regular_training_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.source='regular_training' and a.activity_type='training' and coalesce((a.metadata->>'development_eligible')::boolean,true)),
 'camp_days',(select count(distinct a.activity_date) from public.rider_daily_activity a where a.rider_id=p_rider_id and a.activity_date between w.week_start_date and w.week_end_date and a.activity_type='training_camp' and coalesce((a.metadata->>'development_eligible')::boolean,true) and not coalesce((a.metadata->>'missed_day')::boolean,false)),
 'skills',coalesce((select jsonb_agg(k order by points desc,k) from (select key as k,(value #>> '{}')::numeric as points from jsonb_each(w.source_summary->'training_only_progress_v1') where key in ('sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork') and jsonb_typeof(value)='number' and (value #>> '{}')::numeric>0 order by points desc,k limit 4) ranked),'[]'::jsonb));
end $$;
revoke all on function public.get_rider_weekly_training_report_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_weekly_training_report_v1(uuid,uuid) to authenticated;
commit;
-- Release blocker: verify existing summary table policies and RPCs do not expose raw fractions to free clients.
