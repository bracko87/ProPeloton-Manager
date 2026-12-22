-- Disposable review only. Do not enable in production.
begin;
create or replace function private.ppm_championship_travel_guard_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare first_day date; last_day date; duty_race uuid;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) or new.status is distinct from 'confirmed' then return new; end if;
 if tg_table_name='national_championship_duties' then
   first_day:=coalesce(new.duty_start_date,new.duty_date);
   last_day:=coalesce(new.duty_end_date,new.duty_date);
   select case when new.duty_type='qualification' then h.race_id else e.final_race_id end into duty_race
   from public.national_championship_editions e left join public.national_championship_heats h on h.id=new.heat_id where e.id=new.edition_id;
 else
   first_day:=new.duty_date; last_day:=new.duty_date;
   select e.race_id into duty_race from public.world_road_championship_editions e where e.id=new.edition_id;
 end if;
 if exists(select 1 from private.ppm_travel_resource_reservations_v1 s
   join public.race_preparations p on p.id=s.preparation_id
   join public.races r on r.id=p.race_id
   where s.resource_type='rider' and s.resource_id=new.rider_id
   and p.race_id is distinct from duty_race
   and r.status not in ('completed','cancelled','weather_cancelled')
   and lower(s.reserved_during)::date<=last_day
   and upper(s.reserved_during)::date>first_day)
 then raise exception 'Rider has a conflicting early travel reservation' using errcode='23514'; end if;
 return new;
end $$;
revoke all on function private.ppm_championship_travel_guard_v1() from public,anon,authenticated;
create trigger ppm_national_travel_guard_v1 before insert or update on public.national_championship_duties
for each row execute function private.ppm_championship_travel_guard_v1();
create trigger ppm_world_travel_guard_v1 before insert or update on public.world_road_championship_duties
for each row execute function private.ppm_championship_travel_guard_v1();
commit;
-- Remaining: delayed-race extension, shared transaction serialization,
-- automatic championship candidate filtering and functional fixtures.
