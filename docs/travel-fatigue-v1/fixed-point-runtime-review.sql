begin;
alter table private.ppm_travel_fatigue_ledger_v1 add column daily_recovery_points smallint not null default 6 check(daily_recovery_points in (6,8,10,12));
alter table private.ppm_travel_recovery_ledger_v1 drop constraint ppm_travel_recovery_ledger_v1_actual_recovery_check;
alter table private.ppm_travel_recovery_ledger_v1 add constraint ppm_travel_recovery_ledger_v1_actual_recovery_check check(actual_recovery between 0 and 12);
create or replace function private.ppm_team_arrival_recovery_points_v1(p_club uuid,p_country text)
returns integer language sql stable set search_path=pg_catalog as $$
 select private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level)
 from public.get_team_travel_fatigue_profile_v1(p_club,p_country) f
$$;
revoke all on function private.ppm_team_arrival_recovery_points_v1(uuid,text) from public,anon,authenticated;
do $patch$
declare d text; a text; b text;
begin
 select pg_get_functiondef('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)'::regprocedure) into d;
 for a,b in select * from (values
 ('as hotel_bonus into t','as hotel_bonus,private.ppm_team_arrival_recovery_points_v1(rp.club_id,coalesce(to_jsonb(r)->>''country_code'',to_jsonb(r)->>''host_country_code'')) as daily_points into t'),
 ('actual_fatigue,hotel_recovery_bonus)','actual_fatigue,hotel_recovery_bonus,daily_recovery_points)'),
 ('t.hotel_bonus)','t.hotel_bonus,coalesce(t.daily_points,6))'),
 ('private.ppm_accommodation_recovery_v1(t.travel_days::integer,t.actual_fatigue::integer,p_day-t.departure_date,t.hotel_recovery_bonus::integer)','private.ppm_fixed_arrival_recovery_v1(t.travel_days::integer,t.daily_recovery_points::integer,p_day-t.departure_date,p_before)')
 ) v(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected fixed recovery anchor: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
 select pg_get_functiondef('public.get_race_travel_option_v1(uuid,uuid)'::regprocedure) into d;
 for a,b in select * from (values
 ('v_hotel integer;','v_hotel integer; v_points integer;'),
 ('into v_fatigue,v_hotel',' ,private.ppm_arrival_recovery_points_v1(f.flight_class,f.hotel_level) into v_fatigue,v_hotel,v_points'),
 ('select coalesce(max(l.hotel_recovery_bonus),v_hotel) into v_hotel','select coalesce(max(l.hotel_recovery_bonus),v_hotel),coalesce(max(l.daily_recovery_points),v_points) into v_hotel,v_points'),
 ('private.ppm_accommodation_recovery_v1(2,v_fatigue,1,v_hotel)','v_points'),
 ('private.ppm_accommodation_recovery_v1(3,v_fatigue,1,v_hotel)+private.ppm_accommodation_recovery_v1(3,v_fatigue,2,v_hotel)','2*v_points')
 ) v(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected fixed preview anchor: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
end $patch$;
commit;
select 'FIXED POINT RUNTIME INTEGRATION INSTALLED' as result;
