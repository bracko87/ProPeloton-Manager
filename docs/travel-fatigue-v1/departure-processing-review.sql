-- Local review only. Requires all lifecycle patches.
begin;
create or replace function private.ppm_record_due_departures_v1(p_day date)
returns integer language plpgsql set search_path=pg_catalog as $$
declare t record; n integer:=0;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return 0; end if;
 for t in select preparation_id,departure_game_at from private.ppm_race_travel_plans_v1
 where actual_departure_game_at is null and departure_game_at::date=p_day
 order by preparation_id
 loop
 if private.ppm_record_departure_v1(t.preparation_id,t.departure_game_at) then n:=n+1; end if;
 end loop;
 return n;
end $$;
revoke all on function private.ppm_record_due_departures_v1(date) from public,anon,authenticated;
do $$
declare d text; needle text:='v_processed_date := (v_current_game_date - interval ''1 day'')::date;';
begin
 d:=pg_get_functiondef('public.process_daily_fatigue()'::regprocedure);
 if position('private.ppm_apply_travel_recovery_v1' in d)=0 then raise exception 'Missing fatigue integration'; end if;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected daily date anchor'; end if;
 execute replace(d,needle,needle||chr(10)||'  perform private.ppm_record_due_departures_v1(v_processed_date);');
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 needle:='t.departure_game_at::date';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected travel date anchor'; end if;
 -- An early plan without recorded departure must not fall back to normal travel.
 needle:='coalesce((select t.departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id),r.start_date::date-1)';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected early travel fallback'; end if;
 execute replace(d,needle,'case when exists(select 1 from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id) then (select t.actual_departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id) else r.start_date::date-1 end');
 d:=pg_get_functiondef('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)'::regprocedure);
 needle:='p.departure_game_at::date=p_day';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected fatigue ledger departure anchor'; end if;
 execute replace(d,needle,'p.actual_departure_game_at::date=p_day');
end $$;
commit;
-- Departure is recorded retrospectively by the daily processor, not in real time.
-- Missed departures, schedule changes, concurrent processing and actual
-- resource eligibility at departure still require functional verification.
