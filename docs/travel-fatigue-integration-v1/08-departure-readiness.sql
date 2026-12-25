-- Local candidate: capture actual in-game readiness, never backdate it.
begin;
alter table private.ppm_race_travel_plans_v1 add column finalized_game_at timestamp;
create function private.ppm_capture_travel_readiness_v1()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if new.status in ('submitted','locked','sent_to_engine','auto_defaulted')
 and old.status not in ('submitted','locked','sent_to_engine','auto_defaulted') then
 update private.ppm_race_travel_plans_v1
 set finalized_game_at=public.get_current_game_timestamp() at time zone 'UTC'
 where preparation_id=new.id and finalized_game_at is null
 and coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false);
 end if;
 return new;
end $$;
revoke all on function private.ppm_capture_travel_readiness_v1() from public,anon,authenticated;
create trigger ppm_capture_travel_readiness_v1 after update of status on public.race_preparations
for each row execute function private.ppm_capture_travel_readiness_v1();
do $patch$
declare d text; a text:='and t.actual_departure_game_at is null';
begin
 d:=pg_get_functiondef('private.ppm_record_departure_v1(uuid,timestamp)'::regprocedure);
 if (length(d)-length(replace(d,a,'')))/length(a)<>1 then raise exception 'Unexpected departure baseline'; end if;
 execute replace(d,a,a||' and t.finalized_game_at <= p_at');
end $patch$;
commit;
