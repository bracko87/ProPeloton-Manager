-- Disposable review only. Pure balancing helper; no runtime hooks.
begin;
create or replace function private.ppm_early_arrival_recovery_v1(
 p_travel_days integer,p_actual_travel_fatigue integer,p_recovery_day integer
) returns integer language sql immutable strict set search_path=pg_catalog as $$
 select case when p_travel_days in (2,3)
 and p_recovery_day between 1 and p_travel_days-1
 then greatest(0,least(2,least(10,p_actual_travel_fatigue)/2-2*(p_recovery_day-1)))
 else 0 end
$$;
revoke all on function private.ppm_early_arrival_recovery_v1(integer,integer,integer) from public,anon,authenticated;
do $$
begin
 if exists(select 1 from (values
 (1,10,1,0),(2,0,1,0),(3,1,1,0),(2,4,1,2),
 (2,10,2,0),(3,8,1,2),(3,8,2,2),(3,6,2,1),
 (3,10,3,0),(3,-1,1,0)
 ) v(days,load,day,expected)
 where private.ppm_early_arrival_recovery_v1(days,load,day) is distinct from expected)
 then raise exception 'Early arrival balance assertion failed'; end if;
end $$;
commit;
-- Proposed tuning: at most 2 extra points per eligible recovery day,
-- total never above half of actual travel load (existing load cap 10).
-- Runtime must use persisted actual applied travel fatigue, confirmed arrival,
-- no racing/travel on recovery day, exactly-once daily processing and floor 0.
-- No global recovery changes. Do not activate before integration tests.
