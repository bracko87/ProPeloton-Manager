\set ON_ERROR_STOP on
-- Run only in the isolated travel database after active-reservation-overlap-review.sql.
do $$
begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature must be disabled'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Expected empty review plans'; end if;
end $$;
\ir championship-conflict-review.sql
\ir delayed-reservation-review.sql
\ir postponement-review.sql
\ir departure-state-review.sql
do $$
begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature unexpectedly enabled'; end if;
 if (select count(*) from pg_trigger where not tgisinternal and tgname in ('ppm_national_travel_guard_v1','ppm_world_travel_guard_v1','ppm_preserve_travel_lock_v1','ppm_prevent_departure_rewrite_v1'))<>4 then raise exception 'Missing lifecycle triggers'; end if;
 if private.ppm_record_departure_v1('00000000-0000-0000-0000-000000000000'::uuid,'2000-01-17 12:00'::timestamp) is distinct from false then raise exception 'Disabled departure guard failed'; end if;
end $$;
\echo TRAVEL LIFECYCLE INSTALL PASSED; FEATURE DISABLED
