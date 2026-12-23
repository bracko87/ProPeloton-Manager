begin;
-- Supersedes the uninstalled percentage proposal.
create or replace function private.ppm_arrival_recovery_points_v1(p_flight text,p_hotel text)
returns integer language sql immutable set search_path=pg_catalog as $$
 select case
 when p_flight='first' and p_hotel='premium' then 12
 when p_flight='business' and p_hotel='premium' then 10
 when p_flight in ('premium_economy','business','first') and p_hotel in ('standard','premium') then 8
 else 6 end
$$;
create or replace function private.ppm_fixed_arrival_recovery_v1(p_days integer,p_daily_points integer,p_rest_day integer,p_current_fatigue integer)
returns integer language sql immutable strict set search_path=pg_catalog as $$
 select case when p_days in (2,3) and p_rest_day between 1 and p_days-1
 then greatest(0,least(p_current_fatigue,p_daily_points,12)) else 0 end
$$;
revoke all on function private.ppm_arrival_recovery_points_v1(text,text),private.ppm_fixed_arrival_recovery_v1(integer,integer,integer,integer) from public,anon,authenticated;
do $test$
begin
 if private.ppm_arrival_recovery_points_v1('economy','budget')<>6
 or private.ppm_arrival_recovery_points_v1('premium_economy','standard')<>8
 or private.ppm_arrival_recovery_points_v1('business','premium')<>10
 or private.ppm_arrival_recovery_points_v1('first','premium')<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,1,100)<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,2,60)<>12
 or private.ppm_fixed_arrival_recovery_v1(3,12,2,5)<>5
 or private.ppm_fixed_arrival_recovery_v1(1,12,1,100)<>0
 or private.ppm_fixed_arrival_recovery_v1(2,12,2,100)<>0
 or private.ppm_fixed_arrival_recovery_v1(3,12,3,100)<>0
 then raise exception 'Fixed recovery primitive mismatch'; end if;
end $test$;
commit;
select 'FIXED POINT BALANCE PRIMITIVES PASSED' as result;
