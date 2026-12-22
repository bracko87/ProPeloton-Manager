-- Local review only; requires active-reservation-overlap and championship-conflict patches.
begin;
create or replace function private.ppm_travel_window_conflicts_v1(p_window tsrange,p_first date,p_last date,p_now timestamp)
returns boolean language sql immutable strict set search_path=pg_catalog as $$
 select lower(p_window)::date<=p_last
 and (upper(p_window)::date>p_first or p_now>=upper(p_window));
$$;
revoke all on function private.ppm_travel_window_conflicts_v1(tsrange,date,date,timestamp) from public,anon,authenticated;
do $$
declare d text; needle text; replacement text;
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 needle:='and lower(s.reserved_during)::date<=tr.end_date';
 replacement:='and private.ppm_travel_window_conflicts_v1(s.reserved_during,tr.start_date,tr.end_date,public._get_current_game_clock_ts())';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected regular reservation anchor'; end if;
 d:=replace(d,needle,replacement);
 execute d;
 d:=pg_get_functiondef('private.ppm_championship_travel_guard_v1()'::regprocedure);
 needle:='and lower(s.reserved_during)::date<=last_day';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected championship reservation anchor'; end if;
 d:=replace(d,needle,'and private.ppm_travel_window_conflicts_v1(s.reserved_during,first_day,last_day,public._get_current_game_clock_ts())');
 needle:='and upper(s.reserved_during)::date>first_day';
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>1 then raise exception 'Unexpected championship end anchor'; end if;
 execute replace(d,needle,'');
end $$;
do $$
declare w tsrange:=tsrange('2000-01-16 12:00','2000-01-21 00:00','[)');
begin
 if not private.ppm_travel_window_conflicts_v1(w,'2000-01-19','2000-01-20','2000-01-17') then raise exception 'Overlap missed'; end if;
 if private.ppm_travel_window_conflicts_v1(w,'2000-01-22','2000-01-23','2000-01-17') then raise exception 'Future race blocked'; end if;
 if not private.ppm_travel_window_conflicts_v1(w,'2000-01-22','2000-01-23','2000-01-21') then raise exception 'Overdue hold missed'; end if;
 if private.ppm_travel_window_conflicts_v1(w,'2000-01-10','2000-01-15','2000-01-21') then raise exception 'Earlier race blocked'; end if;
end $$;
commit;
-- Still requires finalization-time rechecks, concurrency and postponement fixtures.
