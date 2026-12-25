-- Local candidate: missed early departure uses ordinary travel day.
begin;
do $patch$
declare d text;
 a text:='(select t.actual_departure_game_at::date from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)';
 b text:='(select case when t.actual_departure_game_at is not null then t.actual_departure_game_at::date when t.finalized_game_at is not null and t.finalized_game_at::date<=r.start_date::date-1 then r.start_date::date-1 else null end from private.ppm_race_travel_plans_v1 t where t.preparation_id=rp.id)';
begin
 d:=pg_get_functiondef('public.get_rider_travel_fatigue_impacts_for_date_v1(date)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected travel fatigue date baseline'; end if;
 execute replace(d,a,b);
end $patch$;
commit;
