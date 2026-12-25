-- Local review only. No cron installation or production activation.
begin;
set local lock_timeout='3s';
create or replace function private.ppm_dispatch_due_departures_v1()
returns integer language plpgsql set search_path=pg_catalog as $fn$
begin
 if not pg_try_advisory_xact_lock(hashtextextended('ppm-minute-departure-dispatch-v1',0)) then return 0; end if;
 if not exists(select 1 from public.game_state where id=true and not is_paused)
 or not exists(select 1 from public.game_clock_config where id=true and not is_paused and speed_multiplier>0)
 or not exists(select 1 from private.ppm_travel_engine_config_v1 where singleton and enabled)
 then return 0; end if;
 return private.ppm_record_due_departures_v1(public.get_current_game_date_date());
end $fn$;
revoke all on function private.ppm_dispatch_due_departures_v1() from public,anon,authenticated;
commit;
