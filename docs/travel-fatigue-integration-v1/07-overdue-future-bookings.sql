-- Local review only: overdue departed resources cannot be booked for future races.
begin;
do $patch$
declare
 d text;
 a text:='and private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>=tr.start_date';
 b text:='and (private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>=tr.start_date or private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))>coalesce(r.end_date::date,r.start_date::date))';
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected delay overlap baseline'; end if;
 execute replace(d,a,b);
end $patch$;
commit;
