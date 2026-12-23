begin;
alter table private.ppm_travel_fatigue_ledger_v1 add column hotel_recovery_bonus smallint not null default 0 check(hotel_recovery_bonus between 0 and 1);
alter table private.ppm_travel_recovery_ledger_v1 drop constraint ppm_travel_recovery_ledger_v1_actual_recovery_check;
alter table private.ppm_travel_recovery_ledger_v1 add constraint ppm_travel_recovery_ledger_v1_actual_recovery_check check(actual_recovery between 0 and 3);
do $patch$
declare d text; a text; b text; i integer;
begin
 select pg_get_functiondef('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)'::regprocedure) into d;
 for a,b in select * from (values
 ('select p.preparation_id,p.travel_days into t','select p.preparation_id,p.travel_days,private.ppm_hotel_recovery_bonus_v1(rp.club_id,coalesce(to_jsonb(r)->>''country_code'',to_jsonb(r)->>''host_country_code'')) as hotel_bonus into t'),
 ('departure_date,travel_days,actual_fatigue)','departure_date,travel_days,actual_fatigue,hotel_recovery_bonus)'),
 ('t.travel_days,greatest(0,least(10,p_delta)))','t.travel_days,greatest(0,least(10,p_delta)),t.hotel_bonus)'),
 ('private.ppm_early_arrival_recovery_v1(t.travel_days::integer,t.actual_fatigue::integer,p_day-t.departure_date)','private.ppm_accommodation_recovery_v1(t.travel_days::integer,t.actual_fatigue::integer,p_day-t.departure_date,t.hotel_recovery_bonus::integer)')
 ) v(a,b) loop
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected accommodation integration anchor: %',a; end if;
 d:=replace(d,a,b);
 end loop;
 execute d;
end $patch$;
commit;
select 'ACCOMMODATION LEDGER INTEGRATION INSTALLED' as result;
