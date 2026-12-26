-- Pilot isolation; install after 01-10, only while disabled and no plans exist.
begin;
do $$ begin
 if (select enabled from private.ppm_travel_engine_config_v1 where singleton) is distinct from false or exists(select 1 from private.ppm_race_travel_plans_v1) then raise exception 'Pilot requires disabled empty travel engine'; end if;
end $$;
create table private.ppm_travel_pilot_clubs_v1(club_id uuid primary key references public.clubs(id) on delete restrict);
alter table private.ppm_travel_pilot_clubs_v1 enable row level security;
revoke all on private.ppm_travel_pilot_clubs_v1 from public,anon,authenticated;
create function private.ppm_travel_pilot_club_v1(p_club uuid) returns boolean language sql stable set search_path=pg_catalog as $$
 select coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) and exists(select 1 from private.ppm_travel_pilot_clubs_v1 where club_id=p_club)
$$;
create function private.ppm_travel_pilot_preparation_v1(p_preparation uuid) returns boolean language sql stable set search_path=pg_catalog as $$
 select coalesce((select private.ppm_travel_pilot_club_v1(club_id) from public.race_preparations where id=p_preparation),false)
$$;
revoke all on function private.ppm_travel_pilot_club_v1(uuid),private.ppm_travel_pilot_preparation_v1(uuid) from public,anon,authenticated;
do $patch$
declare x record; d text;
begin
 for x in select * from (values
('private.ppm_effective_composition_deadline_v1(uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_preparation_v1(p_preparation_id)',1),
('private.ppm_team_composition_deadline_v1(uuid,uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club_id)',1),
('private.ppm_set_travel_option_v1(uuid,integer)','select * into strict p from public.race_preparations where id=p_preparation_id;','select * into strict p from public.race_preparations where id=p_preparation_id; if not private.ppm_travel_pilot_club_v1(p.club_id) then raise exception ''Early travel disabled for club'' using errcode=''42501''; end if;',1),
('public.get_race_travel_option_v1(uuid,uuid)','select enabled into v_enabled from private.ppm_travel_engine_config_v1 where singleton;','v_enabled:=private.ppm_travel_pilot_club_v1(p_club_id);',1),
('public.get_club_travel_calendar_v1(uuid,date,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club_id)',1),
('private.ppm_race_extra_lodging_days_v1(uuid,uuid)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_travel_reservation_start_v1(uuid,uuid,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_travel_reservation_end_v1(uuid,uuid,date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(p_club)',1),
('private.ppm_record_departure_v1(uuid,timestamp)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_preparation_v1(p_preparation)',1),
('public.get_rider_travel_fatigue_impacts_for_date_v1(date)','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(rp.club_id)',1),
('private.ppm_capture_travel_readiness_v1()','coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)','private.ppm_travel_pilot_club_v1(new.club_id)',1),
('private.ppm_apply_travel_recovery_v1(uuid,date,integer,integer,boolean)','join public.races r on r.id=rp.race_id','join public.races r on r.id=rp.race_id and private.ppm_travel_pilot_club_v1(rp.club_id)',2)
 ) v(signature,needle,replacement,n)
 loop
 d:=pg_get_functiondef(to_regprocedure(x.signature));
 if d is null or (length(d)-length(replace(d,x.needle,'')))/length(x.needle)<>x.n then raise exception 'Pilot anchor mismatch: %',x.signature; end if;
 execute replace(d,x.needle,x.replacement);
 end loop;
end $patch$;
commit;
