\set ON_ERROR_STOP on
do $$ begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature must be disabled'; end if;
 if exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Expected empty disposable travel plans'; end if;
end $$;
\ir manager-api-review.sql
\ir calendar-api-review.sql
\ir concurrency-review.sql
do $$ begin
 if to_regprocedure('public.get_race_travel_option_v1(uuid,uuid)') is null or to_regprocedure('public.set_race_travel_option_v1(uuid,uuid,integer)') is null or to_regprocedure('public.get_club_travel_calendar_v1(uuid,date,date)') is null then raise exception 'Missing API'; end if;
 if has_function_privilege('anon','public.get_club_travel_calendar_v1(uuid,date,date)','EXECUTE') then raise exception 'Unexpected anonymous access'; end if;
 if (select count(*) from pg_trigger where tgname='aaa_ppm_travel_serialize_v1' and not tgisinternal) <> 4 then raise exception 'Missing serialization triggers'; end if;
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false then raise exception 'Feature unexpectedly enabled'; end if;
end $$;
select 'TRAVEL MANAGER AND CALENDAR INSTALL PASSED; FEATURE DISABLED' as result;
