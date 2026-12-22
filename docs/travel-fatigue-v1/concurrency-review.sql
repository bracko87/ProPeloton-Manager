-- Disposable review only. Global transaction lock is deliberately conservative.
begin;
create or replace function private.ppm_travel_assignment_serialization_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then
   perform pg_advisory_xact_lock(hashtextextended('ppm_travel_assignment_v1',0));
 end if;
 return null;
end $$;
revoke all on function private.ppm_travel_assignment_serialization_v1() from public,anon,authenticated;
do $$
declare v_table text;
begin
 foreach v_table in array array['race_preparations','race_preparation_riders','race_preparation_staff','race_preparation_assets'] loop
   if to_regclass('public.'||v_table) is null then raise exception 'Missing assignment table %',v_table; end if;
   execute format('create trigger aaa_ppm_travel_serialize_v1 before insert or update or delete on public.%I for each statement execute function private.ppm_travel_assignment_serialization_v1()',v_table);
 end loop;
end $$;
commit;
-- This serializes these write paths only; it is not proof of conflict freedom.
-- Test lock ordering against existing club/entry locks, transaction snapshots,
-- national duty writes and scheduler concurrency before enabling. A global lock
-- may reduce throughput; replace with ordered resource locks if tests require.
