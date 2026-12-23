begin;
do $patch$
declare d text; a text; b text;
begin
 select pg_get_functiondef('public.get_race_travel_option_v1(uuid,uuid)'::regprocedure) into d;
 for a,b in select * from (values
 ('v_fatigue integer;','v_fatigue integer; v_hotel integer;'),
 ('select f.net_travel_fatigue into v_fatigue','select f.net_travel_fatigue,private.ppm_hotel_recovery_bonus_v1(p_club_id,coalesce(to_jsonb(r)->>''country_code'',to_jsonb(r)->>''host_country_code'')) into v_fatigue,v_hotel'),
 ('return jsonb_build_object(''estimated_travel_fatigue''','if v_enabled and t.actual_departure_game_at is not null then select coalesce(max(l.hotel_recovery_bonus),v_hotel) into v_hotel from private.ppm_travel_fatigue_ledger_v1 l where l.preparation_id=p_id; end if;'||chr(10)||' return jsonb_build_object(''estimated_travel_fatigue'''),
 ('private.ppm_early_arrival_recovery_v1(2,v_fatigue,1)','private.ppm_accommodation_recovery_v1(2,v_fatigue,1,v_hotel)'),
 ('private.ppm_early_arrival_recovery_v1(3,v_fatigue,1)','private.ppm_accommodation_recovery_v1(3,v_fatigue,1,v_hotel)'),
 ('private.ppm_early_arrival_recovery_v1(3,v_fatigue,2)','private.ppm_accommodation_recovery_v1(3,v_fatigue,2,v_hotel)')
 ) v(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected preview anchor: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
end $patch$;
commit;
select 'ACCOMMODATION PREVIEW INTEGRATION INSTALLED' as result;
