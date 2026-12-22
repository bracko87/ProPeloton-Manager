-- Disposable review only. Requires preceding travel review files.
begin;
create or replace function private.ppm_reserve_travel_resources_v1(p_id uuid)
returns void language plpgsql set search_path=pg_catalog as $$
declare p public.race_preparations%rowtype; t private.ppm_race_travel_plans_v1%rowtype; v_end timestamp; v_start timestamp;
begin
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then return; end if;
 select * into strict p from public.race_preparations where id=p_id for update;
 select * into t from private.ppm_race_travel_plans_v1 where preparation_id=p_id for update;
 if not found then return; end if;
 if p.status not in ('submitted','locked','sent_to_engine') then raise exception 'Finalised preparation required'; end if;
 v_start:=private.ppm_effective_composition_deadline_v1(p_id,public.get_exact_rider_submission_deadline_game_at_v1(p.race_id));
 select (coalesce(end_date,start_date)::date+1)::timestamp into strict v_end from public.races where id=p.race_id and status in ('scheduled','active');
 if v_start is null or v_end<=v_start then raise exception 'Invalid reservation window'; end if;
 if exists(select 1 from public.race_preparation_assets where race_preparation_id=p_id and asset_id is null) then raise exception 'Slot-only assets require reservation support'; end if;
 insert into private.ppm_travel_resource_reservations_v1(preparation_id,resource_type,resource_id,reserved_during)
 select p_id,x.kind,x.id,tsrange(v_start,v_end,'[)') from (
 select 'rider'::text kind,rider_id id from public.race_preparation_riders where race_preparation_id=p_id
 union select 'staff',staff_id from public.race_preparation_staff where race_preparation_id=p_id
 union select 'asset',asset_id from public.race_preparation_assets where race_preparation_id=p_id
 ) x where x.id is not null
 on conflict(preparation_id,resource_type,resource_id) do update set reserved_during=excluded.reserved_during;
end $$;
create or replace function private.ppm_release_travel_resources_v1(p_id uuid)
returns void language plpgsql set search_path=pg_catalog as $$
declare v_status text;
begin
 select r.status into strict v_status from public.race_preparations p join public.races r on r.id=p.race_id where p.id=p_id for update of p;
 if v_status not in ('completed','cancelled','weather_cancelled') or v_status is null then raise exception 'Race terminal status required'; end if;
 delete from private.ppm_travel_resource_reservations_v1 where preparation_id=p_id;
end $$;
revoke all on function private.ppm_reserve_travel_resources_v1(uuid),private.ppm_release_travel_resources_v1(uuid) from public,anon,authenticated;
commit;
-- No triggers installed. Before activation verify actual terminal status vocabulary,
-- normal/national assignment writers, slot-only resources, delayed races,
-- withdrawal handling and immutable finalized resource sets. Reservation and
-- submission must occur in the same transaction. Scheduled end alone is not
-- sufficient to protect delayed races. Do not enable the feature.
