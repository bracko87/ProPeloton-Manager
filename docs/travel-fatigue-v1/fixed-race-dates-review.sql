-- Fixed race dates: no automatic travel rescheduling.
-- Existing Registration V2 scheduling remains untouched.
-- Retain active reservations until terminal race status, including technical delays.
begin;
do $$
begin
 if exists(select 1 from private.ppm_race_travel_plans_v1) then
 raise exception 'Fixed-date review requires no existing travel plans';
 end if;
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then
 raise exception 'Fixed-date review requires disabled feature';
 end if;
end $$;
drop trigger if exists zzzz_ppm_travel_end_date_v1 on public.races;
do $$
declare d text; n text;
begin
 d:=pg_get_functiondef('private.registration_v2_schedule_trigger()'::regprocedure);
 foreach n in array array['NEW.id','OLD.race_id','NEW.race_id'] loop
 d:=replace(d,' PERFORM private.ppm_sync_travel_schedule_v1('||n||');','');
 end loop;
 if position('ppm_sync_travel_schedule_v1' in d)>0 then raise exception 'Unexpected schedule hook remains'; end if;
 execute d;
end $$;
drop function if exists private.ppm_travel_end_date_trigger_v1();
drop function if exists private.ppm_sync_travel_schedule_v1(uuid);
commit;
select 'FIXED RACE DATES REVIEW PASSED; FEATURE DISABLED' as result;
