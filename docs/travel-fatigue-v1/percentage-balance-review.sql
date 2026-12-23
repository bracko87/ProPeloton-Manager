begin;
-- Review-only primitives. Runtime integration follows separately.
create or replace function private.ppm_arrival_recovery_percent_v1(p_days integer,p_flight text,p_hotel text)
returns integer language sql immutable set search_path=pg_catalog as $$
 select case when p_days not in (2,3) or p_days is null then 0
 when p_flight='first' and p_hotel='premium' then case p_days when 2 then 65 else 90 end
 when p_flight in ('business','first') and p_hotel='premium' then case p_days when 2 then 50 else 70 end
 when p_flight in ('premium_economy','business','first') and p_hotel in ('standard','premium') then case p_days when 2 then 40 else 60 end
 else case p_days when 2 then 30 else 50 end end
$$;
create or replace function private.ppm_arrival_recovery_topup_v1(p_arrival integer,p_current integer,p_days integer,p_percent integer,p_rest_day integer)
returns integer language sql immutable strict set search_path=pg_catalog as $$
 select case when p_days in (2,3) and p_rest_day between 1 and p_days-1 then
 greatest(0,least(100,p_current)-round(greatest(0,least(100,p_arrival))*(1-least(90,greatest(0,p_percent))::numeric*p_rest_day/(100*(p_days-1))))::integer)
 else 0 end
$$;
revoke all on function private.ppm_arrival_recovery_percent_v1(integer,text,text),private.ppm_arrival_recovery_topup_v1(integer,integer,integer,integer,integer) from public,anon,authenticated;
do $test$
begin
 if private.ppm_arrival_recovery_percent_v1(3,'first','premium')<>90
 or private.ppm_arrival_recovery_percent_v1(3,'business','premium')<>70
 or private.ppm_arrival_recovery_percent_v1(3,'premium_economy','standard')<>60
 or private.ppm_arrival_recovery_percent_v1(3,'economy','budget')<>50
 or private.ppm_arrival_recovery_percent_v1(2,'first','premium')<>65
 or private.ppm_arrival_recovery_percent_v1(1,'first','premium')<>0
 or private.ppm_arrival_recovery_topup_v1(60,48,3,90,1)<>15
 or private.ppm_arrival_recovery_topup_v1(60,21,3,90,2)<>15
 or private.ppm_arrival_recovery_topup_v1(60,5,3,90,2)<>0
 or private.ppm_arrival_recovery_topup_v1(60,60,3,90,3)<>0
 then raise exception 'Percentage recovery primitive mismatch'; end if;
end $test$;
commit;
select 'PERCENTAGE BALANCE PRIMITIVES PASSED' as result;
