\set ON_ERROR_STOP on
-- Isolated local database only, after test-lifecycle-review.sql.
do $$
begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature must remain disabled'; end if;
end $$;
\ir departure-processing-review.sql
\ir schedule-sync-review.sql
do $$
begin
 if private.ppm_record_due_departures_v1('2000-01-17'::date) is distinct from 0 then raise exception 'Disabled departure processing failed'; end if;
 perform private.ppm_sync_travel_schedule_v1('00000000-0000-0000-0000-000000000000'::uuid);
 if position('ppm_record_due_departures_v1' in pg_get_functiondef('public.process_daily_fatigue()'::regprocedure))=0 then raise exception 'Missing departure processor'; end if;
 if position('ppm_sync_travel_schedule_v1' in pg_get_functiondef('private.registration_v2_schedule_trigger()'::regprocedure))=0 then raise exception 'Missing schedule integration'; end if;
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature unexpectedly enabled'; end if;
end $$;
\echo TRAVEL PROCESSING INSTALL PASSED; FEATURE DISABLED
