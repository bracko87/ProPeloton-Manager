begin;
create or replace function public.premium_get_rider_v29_weekly_report_v1(p_club_id uuid)
returns table(rider_id uuid, rider_age integer, period_start date, period_end date, net_change integer)
language plpgsql stable security definer set search_path = pg_catalog, public
as $$
declare
  v_start date;
  v_end date;
  v_today date := public.get_current_game_date_date();
begin
  perform public.premium_assert_manager_access_v1(p_club_id);
  select s.week_start_date, s.week_end_date into v_start, v_end
  from public.rider_weekly_skill_changes s
  where s.attribute_code = '__summary__'
    and s.source_summary->>'engine' = 'v29'
    and s.week_end_date - s.week_start_date = 6
    and s.week_end_date < v_today
    and extract(isodow from s.week_start_date) = 3
  order by s.week_end_date desc limit 1;
  return query
  select cr.rider_id, extract(year from age(v_today,r.birth_date))::integer,
    v_start, v_end + 1, s.total_net_change::integer
  from public.club_riders cr
  join public.riders r on r.id = cr.rider_id
  left join public.rider_weekly_skill_changes s
    on s.rider_id = cr.rider_id and s.week_start_date = v_start
    and s.week_end_date = v_end and s.attribute_code = '__summary__'
    and s.source_summary->>'engine' = 'v29'
  where cr.club_id = p_club_id;
end;
$$;
revoke all on function public.premium_get_rider_v29_weekly_report_v1(uuid) from public, anon;
grant execute on function public.premium_get_rider_v29_weekly_report_v1(uuid) to authenticated;
commit;
