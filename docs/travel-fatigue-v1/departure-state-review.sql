-- Local review only. No activation.
begin;
alter table private.ppm_race_travel_plans_v1
 add column actual_departure_game_at timestamp;
create or replace function private.ppm_record_departure_v1(p_preparation uuid,p_at timestamp)
returns boolean language plpgsql set search_path=pg_catalog as $$
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return false; end if;
 update private.ppm_race_travel_plans_v1 t
 set actual_departure_game_at=p_at
 from public.race_preparations p,public.races r
 where t.preparation_id=p_preparation and p.id=t.preparation_id and r.id=p.race_id
 and t.actual_departure_game_at is null
 and p_at>=t.departure_game_at and p_at<t.race_start_game_at
 and p.status in ('submitted','locked','sent_to_engine')
 and r.status not in ('completed','cancelled','weather_cancelled')
 and exists(select 1 from private.ppm_travel_resource_reservations_v1 s where s.preparation_id=t.preparation_id and s.resource_type='rider');
 return found;
end $$;
revoke all on function private.ppm_record_departure_v1(uuid,timestamp) from public,anon,authenticated;
create or replace function private.ppm_prevent_departure_rewrite_v1()
returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if old.actual_departure_game_at is not null and new.actual_departure_game_at is distinct from old.actual_departure_game_at then
 raise exception 'Recorded departure cannot be rewritten';
 end if;
 return new;
end $$;
revoke all on function private.ppm_prevent_departure_rewrite_v1() from public,anon,authenticated;
create trigger ppm_prevent_departure_rewrite_v1 before update on private.ppm_race_travel_plans_v1
for each row execute function private.ppm_prevent_departure_rewrite_v1();
commit;
-- Pending: trusted clock processor, missed departures, reschedule synchronization,
-- and atomic fatigue ledger integration. This helper alone does not record travel.
