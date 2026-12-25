begin;
set local lock_timeout='3s';
create or replace function private.ppm_release_vehicles_on_race_completion_v1()
returns trigger language plpgsql security definer set search_path to 'pg_catalog' as $fn$
declare t text;
begin
 if new.status='completed' and old.status is distinct from new.status then
  foreach t in array array['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] loop
   execute format('update public.%I a set status=''available'',current_assignment_type=null,current_assignment_id=null,current_assignment_label=null,assignment_locked=false,assignment_start_game_date=null,assignment_end_game_date=null,updated_at=now() where a.status=''assigned'' and a.current_assignment_type=''race_preparation'' and exists(select 1 from public.race_preparations p where p.id=a.current_assignment_id and p.race_id=$1 and p.club_id=a.club_id)',t) using new.id;
  end loop;
 end if;
 return new;
end $fn$;
revoke all on function private.ppm_release_vehicles_on_race_completion_v1() from public,anon,authenticated;
create trigger ppm_release_vehicles_on_race_completion_v1 after update of status on public.races for each row when (new.status='completed' and old.status is distinct from new.status) execute function private.ppm_release_vehicles_on_race_completion_v1();
commit;
