begin;
set local lock_timeout='3s';
do $patch$
declare d text; a text:='t.composition_lock_game_at::date';
begin
 d:=pg_get_functiondef('private.ppm_travel_reservation_start_v1(uuid,uuid,date)'::regprocedure);
 if md5(d)<>'6c97fa7d4b8e8b41a1cbfdda33766212' then raise exception 'Unexpected reservation baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected reservation anchor'; end if;
 execute replace(d,a,'t.departure_game_at::date');
end $patch$;
commit;
