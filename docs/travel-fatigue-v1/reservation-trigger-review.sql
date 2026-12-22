-- Local review only. Feature must remain disabled until all assignment paths are tested.
begin;
create or replace function private.ppm_travel_finalization_trigger_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return new; end if;
 if not exists(select 1 from private.ppm_race_travel_plans_v1 where preparation_id=new.id) then return new; end if;
 if new.status in ('submitted','locked','sent_to_engine') then
   perform private.ppm_reserve_travel_resources_v1(new.id);
 end if;
 return new;
end $$;
revoke all on function private.ppm_travel_finalization_trigger_v1() from public,anon,authenticated;
-- Deferred so child resource writes in the submission transaction are visible.
create constraint trigger zzzz_ppm_travel_finalization_v1
after insert or update of status,startlist_status on public.race_preparations
deferrable initially deferred for each row
execute function private.ppm_travel_finalization_trigger_v1();

create or replace function private.ppm_travel_terminal_trigger_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.status in ('completed','cancelled','weather_cancelled') then
   delete from private.ppm_travel_resource_reservations_v1 s
   using public.race_preparations p where p.id=s.preparation_id and p.race_id=new.id;
 end if;
 return new;
end $$;
revoke all on function private.ppm_travel_terminal_trigger_v1() from public,anon,authenticated;
create trigger zzzz_ppm_travel_terminal_v1 after update of status on public.races
for each row when (old.status is distinct from new.status)
execute function private.ppm_travel_terminal_trigger_v1();

-- A reservation remains authoritative until explicit release. Consumers must
-- check this helper in addition to the scheduled interval overlap checks.
create or replace function private.ppm_travel_resource_held_v1(p_type text,p_resource uuid,p_other_preparation uuid,p_at timestamp)
returns boolean language sql stable set search_path=pg_catalog as $$
 select exists(
   select 1 from private.ppm_travel_resource_reservations_v1 s
   join public.race_preparations p on p.id=s.preparation_id
   join public.races r on r.id=p.race_id
   where s.resource_type=p_type and s.resource_id=p_resource
     and s.preparation_id is distinct from p_other_preparation
     and lower(s.reserved_during)<=p_at
     and r.status not in ('completed','cancelled','weather_cancelled')
 );
$$;
revoke all on function private.ppm_travel_resource_held_v1(text,uuid,uuid,timestamp) from public,anon,authenticated;
commit;
-- Pending: wire held-resource helper into all regular/national assignment paths;
-- verify terminal status vocabulary, withdrawal, rescheduling, deferred trigger
-- ordering, concurrent writers, and slot-only equipment. Do not activate.
