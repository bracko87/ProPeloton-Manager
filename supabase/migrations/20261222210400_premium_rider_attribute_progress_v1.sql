create or replace function public.premium_get_rider_attribute_progress_v1(p_club_id uuid)
returns table(rider_id uuid,attribute_code text,progress_points numeric)
language plpgsql security definer set search_path=pg_catalog,public as $$
begin
  perform public.premium_assert_manager_access_v1(p_club_id);
  return query
  select distinct cr.rider_id,s.code,coalesce(b.progress_points,0)::numeric
  from public.club_riders cr
  cross join (values ('sprint'),('climbing'),('time_trial'),('endurance'),('flat'),('recovery'),('resistance'),('race_iq'),('teamwork')) s(code)
  left join public.rider_attribute_progress_bank b on b.rider_id=cr.rider_id and b.attribute_code=s.code
  where cr.club_id=p_club_id;
end $$;
revoke all on function public.premium_get_rider_attribute_progress_v1(uuid) from public,anon;
grant execute on function public.premium_get_rider_attribute_progress_v1(uuid) to authenticated,service_role;
