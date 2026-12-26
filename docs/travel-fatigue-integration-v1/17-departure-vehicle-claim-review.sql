-- Review only. Caller must hold club lock and reconcile optional failures before departure.
begin;
create or replace function private.ppm_claim_departure_vehicle_v1(p_preparation uuid,p_key text,p_asset uuid,p_at timestamp without time zone)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; n integer;
begin
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null or not private.ppm_travel_pilot_preparation_v1(p_preparation) then return false; end if;
 execute format($q$
 update public.%I c set status='assigned',current_assignment_type='race_preparation',
 current_assignment_id=p.id,current_assignment_label=r.name,assignment_locked=true,
 assignment_start_game_date=$3::date,assignment_end_game_date=r.end_date::date,updated_at=now()
 from public.race_preparations p join public.races r on r.id=p.race_id
 join private.ppm_race_travel_plans_v1 t on t.preparation_id=p.id
 where p.id=$1 and c.id=$2 and c.club_id=p.club_id and c.condition_percent>=30
 and p.status in ('submitted','locked','sent_to_engine') and r.status in ('scheduled','active')
 and t.actual_departure_game_at is null and t.finalized_game_at<=$3
 and $3>=t.departure_game_at and $3<t.race_start_game_at
 and exists(select 1 from public.race_preparation_assets a where a.race_preparation_id=p.id and a.asset_id=c.id and a.asset_key=$4)
 and ((c.status='available' and not coalesce(c.assignment_locked,false))
 or (c.status='assigned' and c.current_assignment_type='race_preparation' and
 (c.current_assignment_id=p.id or (c.assignment_end_game_date<$3::date and exists(
 select 1 from public.race_preparations prior join public.races old on old.id=prior.race_id
 where prior.id=c.current_assignment_id and prior.club_id=p.club_id and old.status='completed')))))
 and not exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='asset' and b.resource_id=c.id)
 $q$,tab) using p_preparation,p_asset,p_at,p_key;
 get diagnostics n=row_count;
 return n=1;
end $fn$;
revoke all on function private.ppm_claim_departure_vehicle_v1(uuid,text,uuid,timestamp without time zone) from public,anon,authenticated;
commit;
