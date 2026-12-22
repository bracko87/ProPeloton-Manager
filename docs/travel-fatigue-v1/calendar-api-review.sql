begin;
create or replace function public.get_club_travel_calendar_v1(p_club_id uuid,p_from date,p_to date)
returns table(race_id uuid,race_name text,travel_days smallint,departure_game_at timestamp,composition_lock_game_at timestamp,actual_departure_game_at timestamp)
language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if auth.uid() is null or not exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_user_id=auth.uid()) then raise exception 'Not authorized' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>62 then raise exception 'Invalid calendar period'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return; end if;
 return query select r.id,r.name::text,t.travel_days,t.departure_game_at,private.ppm_effective_composition_deadline_v1(p.id,public.get_exact_rider_submission_deadline_game_at_v1(r.id)),t.actual_departure_game_at
 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id join public.races r on r.id=p.race_id
 where p.club_id=p_club_id and r.status not in ('cancelled','weather_cancelled')
 and t.original_lock_game_at::date<=p_to and r.start_date::date>=p_from
 order by t.departure_game_at,r.id;
end $$;
revoke all on function public.get_club_travel_calendar_v1(uuid,date,date) from public,anon,authenticated;
grant execute on function public.get_club_travel_calendar_v1(uuid,date,date) to authenticated;
commit;
