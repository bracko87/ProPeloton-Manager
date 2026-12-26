begin;
create or replace function private.ppm_can_defer_vehicle_assignment_v1(
 p_target_preparation uuid, p_current_preparation uuid, p_asset uuid
) returns boolean
language sql stable set search_path to 'pg_catalog'
as $function$
 select coalesce(exists(
  select 1
  from public.race_preparations target
  join private.ppm_race_travel_plans_v1 t on t.preparation_id=target.id
  join public.race_preparations prior on prior.id=p_current_preparation
  join public.races r on r.id=prior.race_id
  join public.race_preparation_assets a on a.race_preparation_id=prior.id and a.asset_id=p_asset
  where target.id=p_target_preparation
    and prior.id<>target.id
    and prior.club_id=target.club_id
    and private.ppm_travel_pilot_club_v1(target.club_id)
    and t.actual_departure_game_at is null
    and t.departure_game_at>(public.get_current_game_timestamp() at time zone 'UTC')
    and r.status in ('scheduled','active')
    and private.ppm_travel_reservation_end_v1(prior.race_id,prior.club_id,r.end_date::date)<t.departure_game_at::date
    and not exists(
      select 1 from public.get_race_preparation_blocked_resources_v1(target.club_id,target.race_id,target.id) b
      where b.resource_type='asset' and b.resource_id=p_asset
    )
 ),false)
$function$;
revoke all on function private.ppm_can_defer_vehicle_assignment_v1(uuid,uuid,uuid) from public,anon,authenticated;
commit;
