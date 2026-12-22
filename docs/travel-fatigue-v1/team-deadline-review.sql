-- Review candidate; apply after foundation-review.sql in disposable DB only.
begin;
create or replace function private.ppm_effective_composition_deadline_v1(
 p_preparation_id uuid, p_existing_lock timestamp without time zone
) returns timestamp without time zone
language sql stable set search_path = pg_catalog
as $$
 select case when p_existing_lock is null then null
 when coalesce((select enabled from private.ppm_travel_engine_config_v1 where singleton),false)
 then least(p_existing_lock,coalesce((select composition_lock_game_at
 from private.ppm_race_travel_plans_v1 where preparation_id=p_preparation_id),p_existing_lock))
 else p_existing_lock end
$$;
revoke all on function private.ppm_effective_composition_deadline_v1(uuid,timestamp without time zone) from public,anon,authenticated;
-- Verify normal and disabled paths without modifying any race data.
do $$
begin
 if private.ppm_effective_composition_deadline_v1(null,timestamp '2000-02-19 14:30')
 is distinct from timestamp '2000-02-19 14:30' then
 raise exception 'Normal deadline changed'; end if;
 if private.ppm_effective_composition_deadline_v1(null,null) is not null then
 raise exception 'Missing deadline must remain missing'; end if;
end $$;
commit;
-- Not yet wired to quote/save/finalizer. Stored early lock must be preserved
-- across postponements; no plan writer or feature activation is authorized.
