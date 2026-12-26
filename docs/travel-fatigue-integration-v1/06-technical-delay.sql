-- Local review only. Preserve official race dates and normal travel.
begin;
create or replace function private.ppm_travel_reservation_end_v1(p_race uuid,p_club uuid,p_default date)
returns date language sql stable set search_path=pg_catalog as $$
 select case when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 and public.get_current_game_date_date()>p_default
 and exists(select 1 from private.ppm_race_travel_plans_v1 t
 join public.race_preparations p on p.id=t.preparation_id
 join public.races r on r.id=p.race_id
 where p.race_id=p_race and p.club_id=p_club
 and t.actual_departure_game_at is not null
 and r.status in ('scheduled','active')
 and p.status in ('submitted','locked','sent_to_engine','auto_defaulted'))
 then public.get_current_game_date_date() else p_default end
$$;
revoke all on function private.ppm_travel_reservation_end_v1(uuid,uuid,date) from public,anon,authenticated;
do $patch$
declare d text; a text:='coalesce(r.end_date::date,r.start_date::date)'; b text:='private.ppm_travel_reservation_end_v1(r.id,p_club_id,coalesce(r.end_date::date,r.start_date::date))';
begin
 d:=pg_get_functiondef('public.get_race_preparation_blocked_resources_v1(uuid,uuid,uuid)'::regprocedure);
 if position('private.ppm_travel_reservation_start_v1' in d)=0 or position('private.ppm_travel_reservation_end_v1' in d)>0 then raise exception 'Unexpected reservation baseline'; end if;
 if (length(d)-length(replace(d,a,'')))/length(a)<>3 then raise exception 'Reservation end anchors changed'; end if;
 execute replace(d,a,b);
end $patch$;
commit;
