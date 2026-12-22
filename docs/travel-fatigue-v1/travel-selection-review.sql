-- Review only. No public RPC or production activation.
begin;
create or replace function private.ppm_set_travel_option_v1(p_preparation_id uuid,p_days integer)
returns void language plpgsql set search_path=pg_catalog as $$
declare p public.race_preparations%rowtype; v_now timestamp; v_start timestamp; v_lock timestamp; v_new_lock timestamp;
begin
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then raise exception 'Early travel disabled'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id;
 perform 1 from public.race_team_entries where id=p.race_team_entry_id and status='accepted' for update;
 if not found then raise exception 'Accepted entry required'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id for update;
 if p.status is distinct from 'draft' or p.startlist_status is distinct from 'draft' or p.finance_transaction_id is not null then raise exception 'Preparation already finalised'; end if;
 if not private.registration_v2_enabled(p.race_id) then raise exception 'Registration V2 required'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race not scheduled'; end if;
 v_now:=public.get_current_game_timestamp() at time zone 'UTC';
 v_start:=private.registration_v2_stage1_at(p.race_id);
 v_lock:=public.get_exact_rider_submission_deadline_game_at_v1(p.race_id);
 if v_now is null or v_start is null or v_lock is null or v_lock>=v_start then raise exception 'Race clock unavailable'; end if;
 if v_now>=private.ppm_effective_composition_deadline_v1(p.id,v_lock) then raise exception 'Existing composition deadline passed'; end if;
 select composition_lock_game_at into v_new_lock from private.ppm_travel_schedule_v1(v_start,v_lock,p_days);
 if v_new_lock is null or v_now>=v_new_lock then raise exception 'Selected travel deadline passed'; end if;
 if exists(select 1 from private.ppm_travel_resource_reservations_v1 where preparation_id=p.id) then raise exception 'Resources already reserved'; end if;
 if p_days=1 then delete from private.ppm_race_travel_plans_v1 where preparation_id=p.id;
 else insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values(p.id,p_days,v_start)
 on conflict(preparation_id) do update set travel_days=excluded.travel_days,race_start_game_at=excluded.race_start_game_at;
 end if;
end $$;
revoke all on function private.ppm_set_travel_option_v1(uuid,integer) from public,anon,authenticated;
commit;
-- Internal routine only: requires authenticated ownership wrapper, supported
-- entry category checks, atomic reservation lifecycle and rescheduling protection.
-- Never expose directly to clients. No production execution authorized.
