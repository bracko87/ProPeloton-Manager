-- Review only: install together with departure integration.
begin;
set local lock_timeout='3s';
create or replace function private.ppm_selected_vehicle_can_defer_v1(p_preparation uuid,p_club uuid,p_key text,p_asset uuid)
returns boolean language plpgsql set search_path to 'pg_catalog' as $fn$
declare tab text; eligible boolean;
begin
 tab:=case p_key when 'team_car' then 'club_team_cars' when 'team_bus' then 'club_team_buses' when 'equipment_van' then 'club_equipment_vans' when 'medical_van' then 'club_medical_vans' when 'mobile_workshop' then 'club_mobile_workshops' end;
 if tab is null then return false; end if;
 execute format('select private.ppm_can_defer_vehicle_assignment_v1($1,c.current_assignment_id,c.id) from public.%I c where c.id=$2 and c.club_id=$3 and c.condition_percent>=30 and c.status=''assigned'' and c.current_assignment_type=''race_preparation'' for update of c',tab)
 into eligible using p_preparation,p_asset,p_club;
 return coalesce(eligible,false);
end $fn$;
revoke all on function private.ppm_selected_vehicle_can_defer_v1(uuid,uuid,text,uuid) from public,anon,authenticated;
do $patch$
declare d text; oid_target oid; a text:='    v_update_count := 0;';
begin
 select p.oid into strict oid_target from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='submit_race_preparation_v1' and md5(pg_get_functiondef(p.oid))='4a66a56624ce27ec8e6f83d9035c3a44';
 d:=pg_get_functiondef(oid_target);
 -- Restrict replacement to the asset loop, not other update counters.
 a:='  loop'||chr(10)||a||chr(10)||chr(10)||'    if v_asset.asset_key = ''team_bus'' then';
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected submission anchor'; end if;
 execute replace(d,a,replace(a,'    v_update_count := 0;','    if private.ppm_selected_vehicle_can_defer_v1(v_rp.id,p_club_id,v_asset.asset_key,v_asset.asset_id) then continue; end if;'||chr(10)||'    v_update_count := 0;'));
end $patch$;
commit;
