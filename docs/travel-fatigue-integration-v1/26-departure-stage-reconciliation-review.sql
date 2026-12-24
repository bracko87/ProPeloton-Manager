begin;
create or replace function private.ppm_apply_departure_lineup_v1(p_preparation uuid)
returns jsonb language plpgsql set search_path to 'pg_catalog' as $fn$
declare p public.race_preparations%rowtype; plan jsonb; removed uuid[]; added uuid[]; v uuid; n integer;
begin
 select * into strict p from public.race_preparations where id=p_preparation for update nowait;
 if not private.ppm_travel_pilot_preparation_v1(p_preparation) then raise exception 'Not a pilot preparation'; end if;
 if not exists(select 1 from public.races where id=p.race_id and status='scheduled') then raise exception 'Race no longer scheduled'; end if;
 plan:=private.ppm_departure_lineup_preview_v1(p_preparation);
 if not (plan->>'success')::boolean then return plan; end if;
 removed:=array(select value::uuid from jsonb_array_elements_text(plan->'removed'));
 added:=array(select value::uuid from jsonb_array_elements_text(plan->'added'));
 if cardinality(removed)+cardinality(added)=0 then return plan; end if;
 perform 1 from public.race_stage_plans where race_preparation_id=p_preparation order by id for update nowait;
 if exists(select 1 from public.race_stage_plans where race_preparation_id=p_preparation and (status is distinct from 'draft' or coalesce(engine_stage_payload_json,'{}'::jsonb)<>'{}'::jsonb)) then raise exception 'Stage plan already finalized'; end if;
 -- Preserve team strategy and all retained rider entries.
 delete from public.race_stage_plan_riders x using public.race_stage_plans sp where x.race_stage_plan_id=sp.id and sp.race_preparation_id=p_preparation and x.rider_id=any(removed);
 update public.race_stage_plans set
 rider_equipment_json=coalesce(rider_equipment_json,'{}')-removed::text[],
 rider_roles_json=coalesce(rider_roles_json,'{}')-removed::text[],
 rider_supplies_json=coalesce(rider_supplies_json,'{}')-removed::text[],
 rider_individual_tactics_json=coalesce(rider_individual_tactics_json,'{}')-removed::text[]
 where race_preparation_id=p_preparation;
 delete from public.race_preparation_riders where race_preparation_id=p_preparation and rider_id=any(removed);
 foreach v in array added loop
 select min(x) into n from generate_series(1,1000) x where not exists(select 1 from public.race_preparation_riders a where a.race_preparation_id=p_preparation and a.start_number=x);
 insert into public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role,default_equipment_setup_id,availability_snapshot_json,rider_snapshot_json,metadata)
 select p.id,r.id,n,'selected',p.default_equipment_setup_id,jsonb_build_object('availability_status',r.availability_status,'fatigue',r.fatigue,'unavailable_until',r.unavailable_until,'unavailable_reason',r.unavailable_reason),to_jsonb(r),jsonb_build_object('automatic_departure_replacement',true) from public.riders r where r.id=v;
 end loop;
 if not exists(select 1 from public.race_preparation_riders where race_preparation_id=p_preparation and public.race_role_is_captain_v1(race_role)) then
 update public.race_preparation_riders set race_role='team_leader' where id=(select id from public.race_preparation_riders where race_preparation_id=p_preparation order by (rider_id=any(added)) desc,start_number nulls last,id limit 1);
 end if;
 update public.race_preparations set rider_count=(plan->>'rider_count')::integer,metadata=coalesce(metadata,'{}')||jsonb_build_object('departure_lineup_validation',plan) where id=p_preparation;
 perform public.sync_submitted_race_preparation_to_participants_v1(p_preparation);
 return plan;
end $fn$;
revoke all on function private.ppm_apply_departure_lineup_v1(uuid) from public,anon,authenticated;
commit;
