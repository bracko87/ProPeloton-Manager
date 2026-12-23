create or replace function public.get_rider_weekly_direction_v1(p_club_id uuid,p_rider_id uuid)
returns table(attribute_code text,delta_value integer)
language plpgsql stable security definer set search_path=pg_catalog,public as $$
declare v_week date;
begin
  if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid() and c.deleted_at is null)
  or not exists(select 1 from public.club_riders cr where cr.club_id=p_club_id and cr.rider_id=p_rider_id) then
    raise exception 'Access denied' using errcode='42501';
  end if;
  select max(w.week_start_date) into v_week from public.rider_weekly_skill_changes w
  where w.rider_id=p_rider_id and w.attribute_code='__summary__';
  return query select w.attribute_code,w.delta_value::integer
  from public.rider_weekly_skill_changes w
  where w.rider_id=p_rider_id and w.week_start_date=v_week and w.attribute_code<>'__summary__';
end $$;
revoke all on function public.get_rider_weekly_direction_v1(uuid,uuid) from public,anon;
grant execute on function public.get_rider_weekly_direction_v1(uuid,uuid) to authenticated;
