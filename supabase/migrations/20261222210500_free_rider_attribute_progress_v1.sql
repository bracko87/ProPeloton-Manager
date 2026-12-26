create or replace function public.get_rider_top_training_progress_v1(p_club_id uuid,p_rider_id uuid)
returns table(attribute_code text,skill_value integer,progress_points numeric)
language plpgsql security definer set search_path=pg_catalog,public as $$
begin
  if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
    or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
    raise exception 'Access denied' using errcode='42501';
  end if;
  return query
  select s.code,s.val,coalesce(b.progress_points,0)::numeric
  from public.riders r
  cross join lateral (values ('sprint',r.sprint::integer),('climbing',r.climbing::integer),('time_trial',r.time_trial::integer),('endurance',r.endurance::integer),('flat',r.flat::integer),('recovery',r.recovery::integer),('resistance',r.resistance::integer),('race_iq',r.race_iq::integer),('teamwork',r.teamwork::integer)) s(code,val)
  left join public.rider_attribute_progress_bank b on b.rider_id=r.id and b.attribute_code=s.code
  where r.id=p_rider_id and s.val<100
  order by coalesce(b.progress_points,0) desc,s.code limit 3;
end $$;
revoke all on function public.get_rider_top_training_progress_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_top_training_progress_v1(uuid,uuid) to authenticated;
