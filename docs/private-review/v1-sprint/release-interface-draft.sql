-- REVIEW ONLY. Requires release-reservation-draft.sql in isolated database.
begin;
alter table private.version_i_stage add column frozen_roles jsonb check(jsonb_typeof(frozen_roles)='object');
create function public.version_i_run_route(p_stage uuid,p_run uuid,p_revision text,p_ids uuid[])
returns jsonb language plpgsql security definer set search_path=pg_catalog,pg_temp as $body$
declare
  pilot private.version_i_stage%rowtype;
  reply jsonb;
  roles jsonb;
begin
  if p_stage is null or p_run is null then
    raise exception 'Unexpected pilot identity';
  end if;
  reply:=jsonb_build_object('stage',p_stage,'run',p_run);
  select * into pilot from private.version_i_stage where stage_id=p_stage for update;
  if not found then raise exception 'Missing stage reservation'; end if;
  if not exists(select 1 from public.race_stage_simulation_runs r where r.id=p_run and r.stage_id=p_stage and r.status='running') then raise exception 'Invalid run'; end if;
  if pilot.revision is null then
    return reply||jsonb_build_object('lane','original','revision',null);
  end if;
  if p_revision is distinct from pilot.revision or not exists(
    select from private.mountain_run_v1 b
    join private.mountain_route_v1 m on m.stage_id=b.stage_id and m.candidate is false and m.source_sha is null
    join public.race_stage_simulation_runs r on r.stage_id=b.stage_id and r.id=b.run_id
    join public.race_stages s on s.id=b.stage_id and s.race_id=r.race_id
    join public.race_stage_automation_state a on a.stage_id=b.stage_id and a.simulation_run_id=b.run_id
    where b.stage_id=p_stage and b.run_id=p_run
      and r.engine_version='race_engine_ts_v1' and r.simulation_mode='deterministic_road_race_v1'
      and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
      and s.weather_cancelled is false
      and not exists(select from private.mountain_approval_v1 where stage_id=p_stage)
      and not exists(select from public.race_stage_authoritative_runs where stage_id=p_stage)
      and not exists(select from public.race_stage_calculation_quarantine_v1 where stage_id=p_stage)
      and not exists(select from public.race_engine_mountain_pilot_audit_v1 where stage_id=p_stage)
  ) then raise exception 'Pilot claim, revision or automation ownership mismatch'; end if;
  if p_ids is not null then
    if cardinality(p_ids)<1 or cardinality(p_ids)<>(select count(distinct id) from unnest(p_ids) t(id)) then
      raise exception 'Pilot roster invalid';
    end if;
    roles:=pilot.frozen_roles;
    if roles is null then
      select jsonb_object_agg(id::text,role::text) into roles from public.riders
      where id=any(p_ids) and role::text in ('Sprinter','Climber','Leader','All-rounder','Breakaway','Domestique','TT');
      if roles is null then raise exception 'Missing specialties'; end if;
      update private.version_i_stage set frozen_roles=roles where stage_id=p_stage;
    end if;
    if (select count(*) from jsonb_object_keys(roles))<>cardinality(p_ids)
       or exists(select from unnest(p_ids) t(id) where not (roles ? id::text)) then
      raise exception 'Pilot starter set differs from saved roster';
    end if;
  end if;
  return reply||jsonb_build_object('lane','v1_terrain_i','revision',pilot.revision,'roles',roles);
end;
$body$;
revoke all on function public.version_i_run_route(uuid,uuid,text,uuid[]) from public,anon,authenticated;
grant execute on function public.version_i_run_route(uuid,uuid,text,uuid[]) to service_role;

-- A stale worker cannot submit a baseline or unverified pilot result.
create function private.version_i_submission() returns trigger
language plpgsql security definer set search_path=pg_catalog,pg_temp as $body$
declare
  pilot private.version_i_stage%rowtype;
  v jsonb;
begin
  if new.result_summary_json->>'calculation_contract' is distinct from 'universal_phase11b_calculated_hidden_v1'
     or old.result_summary_json->>'calculation_contract'='universal_phase11b_calculated_hidden_v1' then return new; end if;
  select * into pilot from private.version_i_stage where stage_id=new.stage_id;
  if not found or pilot.revision is null then return new; end if;
  v:=new.result_summary_json#>'{output_snapshot,verification}';
  if pilot.frozen_roles is null or v->>'engineLaneV1' is distinct from 'v1_terrain_i'
     or v->>'primarySourceCommit' is distinct from pilot.revision
     or v->>'terrainPilotRunId' is distinct from new.id::text
     or v->'terrainPilotSynchronized' is distinct from 'true'::jsonb
     or not exists(select from private.mountain_run_v1 b where b.stage_id=new.stage_id and b.run_id=new.id)
     or not exists(select from public.race_stage_automation_state a where a.stage_id=new.stage_id and a.simulation_run_id=new.id)
  then raise exception 'Terrain pilot submission is not verified'; end if;
  return new;
end;
$body$;
revoke all on function private.version_i_submission() from public,anon,authenticated,service_role;
create trigger version_i_submission before update of result_summary_json on public.race_stage_simulation_runs
for each row
execute function private.version_i_submission();
commit;
