begin;
drop function if exists public.premium_get_rider_v29_weekly_report_v1(uuid);
create or replace function public.premium_get_rider_v29_weekly_report_v1(p_club_id uuid)
returns table(rider_id uuid, rider_age integer, period_start date, period_end date, net_change integer, full_name text)
language plpgsql stable security definer set search_path = pg_catalog, public
as $$
declare
  v_start date;
  v_end date;
  v_today date := public.get_current_game_date_date();
begin
  perform public.premium_assert_manager_access_v1(p_club_id);
  select (case when b.completed then b.due_date else b.due_date - 7 end) - 7,
         (case when b.completed then b.due_date else b.due_date - 7 end) - 1
    into v_start, v_end
  from private.development_v29_boundary_control b
  join public.season_transition_control_v1 c on c.timeline_id=b.timeline_id and c.id
  join public.season_transition_timeline_history_v1 h on h.timeline_id=b.timeline_id and h.closed_at is null
  join private.development_v29_handoff f on f.timeline_id=b.timeline_id
  where (case when b.completed then b.due_date else b.due_date - 7 end) - 7 >= f.first_day
    and (case when b.completed then b.due_date else b.due_date - 7 end) <= v_today
    and exists (select 1 from private.development_v29_settlement z where z.timeline_id=b.timeline_id and z.settlement_date=(case when b.completed then b.due_date else b.due_date - 7 end));
  return query
  select cr.rider_id, extract(year from age(v_today,r.birth_date))::integer,
    v_start, v_end + 1, s.total_net_change::integer, concat_ws(' ', r.first_name, r.last_name)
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
