BEGIN;
SET LOCAL lock_timeout='3s';
DO $guard$ BEGIN IF md5(pg_get_functiondef('private.ppm_set_travel_option_v1(uuid,integer)'::regprocedure)) <> 'ac83af5a47870f2434d88b96692bd819' THEN RAISE EXCEPTION 'Unexpected setter version'; END IF; END $guard$;
CREATE OR REPLACE FUNCTION private.ppm_set_travel_option_v1(p_preparation_id uuid, p_days integer)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.race_preparations%rowtype; v_now timestamp; v_start timestamp; v_lock timestamp; v_new_lock timestamp; v_conflicts text;
begin
 if p_days is null or p_days not in (1,2,3) then raise exception 'Invalid travel option'; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false) then raise exception 'Early travel disabled'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id; if not private.ppm_travel_pilot_club_v1(p.club_id) then raise exception 'Early travel disabled for club' using errcode='42501'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('regular-auto-lineup:' || p.club_id::text,0)) then raise exception using errcode='55P03',message='Race preparation busy; please retry'; end if;
 perform 1 from public.race_team_entries where id=p.race_team_entry_id and status='accepted' for update nowait;
 if not found then raise exception 'Accepted entry required'; end if;
 select * into strict p from public.race_preparations where id=p_preparation_id for update nowait;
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
 if exists(select 1 from private.ppm_race_travel_plans_v1 where preparation_id=p.id and actual_departure_game_at is not null) then raise exception 'Departure already recorded'; end if;
 if p_days=1 then delete from private.ppm_race_travel_plans_v1 where preparation_id=p.id;
 else insert into private.ppm_race_travel_plans_v1(preparation_id,travel_days,race_start_game_at) values(p.id,p_days,v_start)
 on conflict(preparation_id) do update set travel_days=excluded.travel_days,race_start_game_at=excluded.race_start_game_at;
 end if;
 -- The existing reservation checker sees the proposed plan within this transaction.
 -- An exception rolls back the plan change together with any conflicting selection.
 select string_agg(format('%s (%s to %s): %s', race_name, start_date, end_date, resources), '; ' order by start_date, race_name) into v_conflicts from (
 select b.blocking_race_name race_name, b.blocking_start_date start_date, b.blocking_end_date end_date, string_agg(distinct b.resource_type || ' ' || coalesce(b.asset_slot_key, b.resource_id::text) || case when b.resource_type <> 'asset' then ' [' || b.resource_id::text || ']' else '' end, ', ') resources
 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b
   where (b.resource_type='rider' and exists(select 1 from public.race_preparation_riders x where x.race_preparation_id=p.id and x.rider_id=b.resource_id))
      or (b.resource_type='staff' and exists(select 1 from public.race_preparation_staff x where x.race_preparation_id=p.id and x.staff_id=b.resource_id))
      or (b.resource_type='asset' and exists(select 1 from public.race_preparation_assets x where x.race_preparation_id=p.id and x.asset_id=b.resource_id))
 group by b.blocking_race_name,b.blocking_start_date,b.blocking_end_date
 ) conflicts;
 if v_conflicts is not null then raise exception 'Travel option conflicts: %', v_conflicts; end if;
end $function$
;
COMMIT;
