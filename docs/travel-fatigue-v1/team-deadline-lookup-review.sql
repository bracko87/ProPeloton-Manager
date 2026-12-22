-- Review candidate only. Apply after team-deadline-review.sql in disposable DB.
begin;
create or replace function private.ppm_team_composition_deadline_v1(
 p_race_id uuid, p_club_id uuid, p_existing_lock timestamp without time zone
) returns timestamp without time zone
language plpgsql stable set search_path = pg_catalog
as $$
declare v_preparation_id uuid;
begin
 if p_existing_lock is null then return null; end if;
 if not coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then return p_existing_lock; end if;
 if p_race_id is null or p_club_id is null then return p_existing_lock; end if;
 if not private.registration_v2_enabled(p_race_id) then return p_existing_lock; end if;
 select rp.id into strict v_preparation_id
 from public.race_preparations rp
 where rp.race_id=p_race_id and rp.club_id=p_club_id;
 return private.ppm_effective_composition_deadline_v1(v_preparation_id,p_existing_lock);
exception when no_data_found then return p_existing_lock;
end;
$$;
revoke all on function private.ppm_team_composition_deadline_v1(uuid,uuid,timestamp without time zone) from public,anon,authenticated;
do $$
begin
 if private.ppm_team_composition_deadline_v1(null,null,timestamp '2000-02-19 14:30')
 is distinct from timestamp '2000-02-19 14:30' then raise exception 'Normal deadline changed'; end if;
end $$;
commit;
-- Integration prerequisite: verify unique race/club preparation identity and
-- actual live function definitions before replacing any existing caller.
-- This helper does not install hooks or activate early travel.
