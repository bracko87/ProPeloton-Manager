-- Local review only. Extend the existing reservation window, never create another reservation system.
begin;
create or replace function private.ppm_travel_reservation_start_v1(p_race uuid,p_club uuid,p_default date)
returns date language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then least(p_default,coalesce((select t.composition_lock_game_at::date from private.ppm_race_travel_plans_v1 t join public.race_preparations p on p.id=t.preparation_id where p.race_id=p_race and p.club_id=p_club),p_default))
 else p_default end
$$;
revoke all on function private.ppm_travel_reservation_start_v1(uuid,uuid,date) from public,anon,authenticated;
do $patch$
declare d text; a text; b text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if md5(d) not in ('0584541f12d907021ee2b6daa79e5211','be7f0d7eac04b5b628dfff41392f3fd1') then raise exception 'Reservation baseline changed'; end if;
 for a,b in select * from (values
 ('r.start_date::date start_date','private.ppm_travel_reservation_start_v1(r.id,p_club_id,r.start_date::date) start_date'),
 ('and r.start_date::date<=tr.end_date','and private.ppm_travel_reservation_start_v1(r.id,p_club_id,r.start_date::date)<=tr.end_date')
 ) x(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a) <> (case when a='r.start_date::date start_date' then 2 else 1 end) then raise exception 'Reservation anchor changed: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
end $patch$;
commit;
-- Selection-time conflict check and lock ordering must be integrated before activation.
