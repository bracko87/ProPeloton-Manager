-- Local review only. Preserve daily caller signature; never backdate departure.
begin;
set local lock_timeout='3s';
create or replace function private.ppm_record_due_departures_v1(p_day date)
returns integer language plpgsql set search_path=pg_catalog as $fn$
declare t record; n integer:=0; v_now timestamp;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return 0; end if;
 if not exists(select 1 from public.game_state where id=true and not is_paused)
 or not exists(select 1 from public.game_clock_config where id=true and not is_paused and speed_multiplier>0) then return 0; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 for t in select x.preparation_id from private.ppm_race_travel_plans_v1 x
 join public.race_preparations p on p.id=x.preparation_id
 join public.races r on r.id=p.race_id
 where x.actual_departure_game_at is null and x.departure_game_at<=v_now
 and x.finalized_game_at<=v_now and v_now<x.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine') and r.status='scheduled'
 and private.ppm_travel_pilot_preparation_v1(x.preparation_id)
 order by x.departure_game_at,x.preparation_id
 loop
 begin
 if private.ppm_record_departure_v1(t.preparation_id,v_now) then n:=n+1; end if;
 exception when others then
 raise warning 'Departure retry required for % [%]: %',t.preparation_id,sqlstate,sqlerrm;
 end;
 end loop;
 return n;
end $fn$;
revoke all on function private.ppm_record_due_departures_v1(date) from public,anon,authenticated;
commit;
