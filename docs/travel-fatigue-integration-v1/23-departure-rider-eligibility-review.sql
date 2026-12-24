begin;
create or replace function private.ppm_departure_eligible_riders_v1(p_preparation uuid)
returns uuid[] language sql stable set search_path to 'pg_catalog' as $fn$
 select coalesce(array_agg(distinct r.id),'{}'::uuid[])
 from public.race_preparations p
 join public.races race on race.id=p.race_id
 join private.ppm_race_travel_plans_v1 t on t.preparation_id=p.id
 join public.club_riders cr on cr.club_id=coalesce(p.participating_club_id,p.club_id)
 join public.riders r on r.id=cr.rider_id
 where p.id=p_preparation
 and lower(coalesce(r.availability_status,'fit')) in ('fit','available','not_fully_fit')
 and (r.unavailable_until is null or r.unavailable_until<t.departure_game_at::date)
 and public.is_developing_rider_race_eligible_v1(r.id,cr.club_id,race.start_date::date)
 and not exists(select 1 from public.rider_health_cases h where h.rider_id=r.id and h.status in ('active','recovering') and h.selection_blocked)
 and not exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='rider' and b.resource_id=r.id)
 and not exists(select 1 from public.race_participant_riders pr join public.races other on other.id=pr.race_id where pr.rider_id=r.id and pr.race_id<>p.race_id and other.status not in ('completed','cancelled','canceled') and other.start_date::date<=coalesce(race.end_date::date,race.start_date::date) and coalesce(other.end_date::date,other.start_date::date)>=t.departure_game_at::date);
$fn$;
revoke all on function private.ppm_departure_eligible_riders_v1(uuid) from public,anon,authenticated;
commit;
