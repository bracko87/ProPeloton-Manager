-- Read-only activity development; no bank or skill mutations.
create or replace function public.get_rider_daily_development_v1(p_club_id uuid,p_rider_id uuid)
returns table(activity_date date,source text,development_points numeric)
language plpgsql stable security definer set search_path=pg_catalog,public as $$
begin
  if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
  or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
    raise exception 'Access denied' using errcode='42501';
  end if;
  return query
  with recent as (
    select a.activity_date,a.source,a.metadata from public.rider_daily_activity a
    where a.rider_id=p_rider_id order by a.activity_date desc limit 5
  )
  select a.activity_date,a.source,
    case when a.source='regular_training' and a.metadata->>'development_eligible'='true'
      then (a.metadata->>'development_value_base')::numeric
        *coalesce((a.metadata->>'weather_modifier')::numeric,1)
        *coalesce((a.metadata->>'availability_modifier')::numeric,1)
    when a.source='training_camp' and a.metadata->>'development_eligible'='true'
      then case when a.metadata->>'missed_day'='true' then 0::numeric
        else (a.metadata->>'development_value_base')::numeric
          *coalesce((a.metadata->>'training_modifier')::numeric,1) end
    when a.source='race' then (
      select sum((j.value #>> '{}')::numeric)
      from public.rider_race_development_events e
      cross join lateral jsonb_each(case when jsonb_typeof(e.progress_bank_progress_json)='object' then e.progress_bank_progress_json else '{}'::jsonb end) j
      where e.rider_id=p_rider_id and e.stage_date=a.activity_date
      and e.applied_to_progress_bank and jsonb_typeof(j.value)='number'
      and j.key in ('sprint','climbing','time_trial','endurance','flat','recovery','resistance','race_iq','teamwork')
    ) else null end
  from recent a order by a.activity_date desc;
end $$;
revoke all on function public.get_rider_daily_development_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_daily_development_v1(uuid,uuid) to authenticated;
