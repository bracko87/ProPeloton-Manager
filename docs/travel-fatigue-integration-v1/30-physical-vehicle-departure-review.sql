begin;
set local lock_timeout='3s';
create or replace function private.ppm_selected_vehicle_can_defer_v1(p_preparation uuid,p_club uuid,p_key text,p_asset uuid)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; eligible boolean;
begin
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 if not exists(select 1 from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.id=p_preparation and p.club_id=p_club and t.actual_departure_game_at is null and t.departure_game_at>public.get_current_game_timestamp()::timestamp) then return false; end if;
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null then return false; end if;
 execute format('select ((c.status=''available'' and not coalesce(c.assignment_locked,false)) or (c.status=''assigned'' and c.current_assignment_type=''race_preparation'' and private.ppm_can_defer_vehicle_assignment_v1($1,c.current_assignment_id,c.id))) from public.%I c where c.id=$2 and c.club_id=$3 and c.condition_percent>=30 and not exists(select 1 from public.race_preparations p cross join lateral public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where p.id=$1 and b.resource_type=''asset'' and b.resource_id=c.id) for update of c',tab)
 into eligible using p_preparation,p_asset,p_club;
 return coalesce(eligible,false);
end $fn$;
revoke all on function private.ppm_selected_vehicle_can_defer_v1(uuid,uuid,text,uuid) from public,anon,authenticated;
commit;
