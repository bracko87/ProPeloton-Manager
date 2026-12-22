\set ON_ERROR_STOP on
-- Run ONLY against a disposable database with the matching production schema.
-- Individual review files commit independently. Never run on production.
\ir foundation-review.sql
\ir resource-reservations-review.sql
\ir team-deadline-review.sql
\ir team-deadline-lookup-review.sql
\ir preparation-hooks-review.sql
\ir scheduler-hooks-review.sql
\ir resource-overlap-hooks-review.sql
\ir travel-selection-review.sql
\ir reservation-lifecycle-review.sql
\ir fatigue-timing-review.sql
\ir recovery-balance-review.sql
\ir fatigue-ledger-review.sql
do $$
begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then
 raise exception 'Feature must remain disabled'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Unexpected travel plans'; end if;
 if exists(select 1 from private.ppm_travel_resource_reservations_v1) then raise exception 'Unexpected reservations'; end if;
end $$;
select 'TRAVEL REVIEW INSTALL PASSED; FEATURE DISABLED' as result;
-- Installation success is not operational acceptance. No runtime activation.
