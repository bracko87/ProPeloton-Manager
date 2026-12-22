\set ON_ERROR_STOP on
begin;
do $$ begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Expected disabled disposable database'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Expected empty travel plans'; end if;
end $$;
update private.ppm_travel_engine_config_v1 set enabled=true where singleton;
do $$
declare s record; d integer; f integer; total integer;
begin
 for d in 1..3 loop
  select * into strict s from private.ppm_travel_schedule_v1(timestamp '2000-01-20 12:00',timestamp '2000-01-19 12:00',d);
  if s.departure_game_at is distinct from timestamp '2000-01-20 12:00'-d*interval '1 day' then raise exception 'Wrong departure for %',d; end if;
  if s.composition_lock_game_at is distinct from timestamp '2000-01-20 12:00'-(case when d=1 then 1 else d+1 end)*interval '1 day' then raise exception 'Wrong lock for %',d; end if;
  for f in 0..10 loop
   total:=private.ppm_early_arrival_recovery_v1(d,f,1)+private.ppm_early_arrival_recovery_v1(d,f,2);
   if total<0 or total>f/2 or total>2*(d-1) then raise exception 'Recovery bound failed %, %',d,f; end if;
  end loop;
 end loop;
 if private.ppm_effective_composition_deadline_v1(null,timestamp '2000-01-19 12:00') is distinct from timestamp '2000-01-19 12:00' then raise exception 'Normal deadline changed'; end if;
end $$;
rollback;
select 'ENABLED TRAVEL PRIMITIVES PASSED; ROLLED BACK' as result;
