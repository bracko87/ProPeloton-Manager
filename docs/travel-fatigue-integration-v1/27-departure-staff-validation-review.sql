begin;
create or replace function private.ppm_validate_departure_staff_v1(p_preparation uuid)
returns integer language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; removed uuid[]; n integer;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 select coalesce(array_agg(s.staff_id),'{}'::uuid[]) into removed from public.race_preparation_staff s
 where s.race_preparation_id=p.id and (not exists(select 1 from public.club_staff cs where cs.id=s.staff_id and cs.club_id=p.club_id and cs.is_active) or exists(select 1 from public.get_race_preparation_blocked_resources_v1(p.club_id,p.race_id,p.id) b where b.resource_type='staff' and b.resource_id=s.staff_id));
 if cardinality(removed)=0 then return 0; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p.id order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p.id and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}')<>'{}')) then raise exception 'Stage plan already finalized'; end if;
 delete from public.race_preparation_staff where race_preparation_id=p.id and staff_id=any(removed);
 get diagnostics n=row_count;
 update public.race_preparations set metadata=coalesce(metadata,'{}')||jsonb_build_object('departure_staff_removed',removed) where id=p.id;
 perform private.ppm_reconcile_departure_bonuses_v1(p.id);
 return n;
end $fn$;
revoke all on function private.ppm_validate_departure_staff_v1(uuid) from public,anon,authenticated;
commit;
