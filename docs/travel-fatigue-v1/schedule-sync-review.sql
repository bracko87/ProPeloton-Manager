-- Local review only. Requires postponement and departure state patches.
begin;
create or replace function private.ppm_sync_travel_schedule_v1(p_race uuid)
returns void language plpgsql set search_path=pg_catalog as $$
declare t record; v_start timestamp; v_end timestamp;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return; end if;
 select private.registration_v2_stage1_at(r.id),
 (coalesce(r.end_date::date,r.start_date::date)+1)::timestamp
 into v_start,v_end from public.races r where r.id=p_race
 and r.status not in ('completed','cancelled','weather_cancelled');
 if not found or v_start is null or v_end is null then return; end if;
 for t in select x.preparation_id from private.ppm_race_travel_plans_v1 x
 join public.race_preparations p on p.id=x.preparation_id
 where p.race_id=p_race order by x.preparation_id for update of x
 loop
 update private.ppm_race_travel_plans_v1 set race_start_game_at=v_start
 where preparation_id=t.preparation_id and race_start_game_at is distinct from v_start;
 update private.ppm_travel_resource_reservations_v1 s
 set reserved_during=tsrange(least(lower(s.reserved_during),x.original_lock_game_at),greatest(upper(s.reserved_during),v_end),'[)')
 from private.ppm_race_travel_plans_v1 x
 where x.preparation_id=t.preparation_id and s.preparation_id=x.preparation_id;
 end loop;
end $$;
revoke all on function private.ppm_sync_travel_schedule_v1(uuid) from public,anon,authenticated;
do $$
declare d text; needle text;
begin
 d:=pg_get_functiondef('private.registration_v2_schedule_trigger()'::regprocedure);
 foreach needle in array array['PERFORM private.registration_v2_refresh_schedule(NEW.id);','PERFORM private.registration_v2_refresh_schedule(OLD.race_id);','PERFORM private.registration_v2_refresh_schedule(NEW.race_id);']
 loop
 if position(needle in d)=0 then raise exception 'Missing registration schedule anchor'; end if;
 d:=replace(d,needle,replace(needle,'registration_v2_refresh_schedule','registration_v2_refresh_schedule')||' '||replace(needle,'registration_v2_refresh_schedule','ppm_sync_travel_schedule_v1'));
 end loop;
 execute d;
end $$;
create or replace function private.ppm_travel_end_date_trigger_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin perform private.ppm_sync_travel_schedule_v1(new.id); return null; end $$;
revoke all on function private.ppm_travel_end_date_trigger_v1() from public,anon,authenticated;
create constraint trigger zzzz_ppm_travel_end_date_v1 after update of end_date on public.races
deferrable initially deferred for each row execute function private.ppm_travel_end_date_trigger_v1();
commit;
-- Exclusion conflicts abort the schedule transaction rather than overwrite holds.
-- This can prevent a legitimate postponement; operational conflict resolution,
-- normal/national assignments and missed departures must be addressed before activation.
