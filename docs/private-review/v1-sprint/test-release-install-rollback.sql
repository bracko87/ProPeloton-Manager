-- Run ONLY against an isolated database with production schema.
BEGIN;
-- REVIEW ONLY. Not a production migration. Install and test in isolation.

set local lock_timeout = '2s';
set local statement_timeout = '15s';
lock table public.race_stage_simulation_runs in share row exclusive mode;
create table private.version_i_control (
  singleton boolean primary key check (singleton),
  enabled boolean not null default false,
  cutoff timestamp not null check (cutoff = timestamp '2000-01-26 00:00:00'),
  revision text not null check (revision ~ '^[0-9a-f]{40}$')
);
create table private.version_i_stage (
  stage_id uuid primary key,
  revision text check (revision is null or revision ~ '^[0-9a-f]{40}$')
);
alter table private.version_i_control enable row level security;
alter table private.version_i_stage enable row level security;
revoke all on private.version_i_control, private.version_i_stage from public, anon, authenticated, service_role;
-- Existing stages retain their original route, including retries.
insert into private.version_i_stage(stage_id)
select distinct stage_id from public.race_stage_simulation_runs where stage_id is not null
union select stage_id from private.mountain_route_v1;
create function private.pin_version_i_claim() returns trigger
language plpgsql security definer set search_path = pg_catalog, pg_temp as $fn$
declare selected_revision text;
begin
  if new.stage_id is null then return new; end if;
  if new.status = 'running'
    and new.engine_version = 'race_engine_ts_v1'
    and new.simulation_mode = 'deterministic_road_race_v1'
    and new.result_summary_json->>'calculation_contract' = 'phase11b_claim_pending_v1'
  then
    select c.revision into selected_revision
    from private.version_i_control c
    join public.race_stages s on s.id = new.stage_id and s.race_id = new.race_id
    where c.enabled
      and public.race_stage_planned_start_game_at_v1(s.id)::timestamp >= c.cutoff
      and s.weather_cancelled is false
      and not exists (select 1 from public.race_stage_simulation_runs r where r.stage_id=s.id and r.id<>new.id)
      and not exists (select 1 from public.race_stage_authoritative_runs r where r.stage_id=s.id)
      and not exists (select 1 from public.race_stage_safe_calculation_v1 r where r.stage_id=s.id)
      and not exists (select 1 from public.race_safe_checkpoint_shards_v1 r where r.stage_id=s.id)
      and not exists (select 1 from public.race_stage_calculation_quarantine_v1 r where r.stage_id=s.id)
      and not exists (select 1 from public.race_engine_mountain_pilot_audit_v1 r where r.stage_id=s.id)
      and not exists (select 1 from private.mountain_approval_v1 r where r.stage_id=s.id)
      and not exists (select 1 from public.race_stage_automation_state r where r.stage_id=s.id and
        (r.attempt_count is distinct from 0 or r.simulation_run_id is not null or r.last_started_at is not null or r.last_published_at is not null));
  end if;
  insert into private.version_i_stage(stage_id,revision) values(new.stage_id,selected_revision)
    on conflict(stage_id) do nothing;
  return new;
end;
$fn$;
revoke all on function private.pin_version_i_claim() from public, anon, authenticated, service_role;
create trigger pin_version_i_claim after insert on public.race_stage_simulation_runs
for each row execute function private.pin_version_i_claim();
-- No control row, no activation. Worker RPC, frozen roles, submission guard,
-- concurrency tests and format coverage must be completed before enabling.

-- REVIEW ONLY. Requires release-reservation-draft.sql in isolated database.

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

DO $test$
BEGIN
 IF EXISTS (SELECT 1 FROM private.version_i_control) THEN RAISE EXCEPTION 'Unexpected activation'; END IF;
 IF EXISTS (SELECT 1 FROM private.version_i_stage WHERE revision IS NOT NULL) THEN RAISE EXCEPTION 'Unexpected candidate pin'; END IF;
 IF EXISTS (SELECT 1 FROM public.race_stage_simulation_runs r WHERE r.stage_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM private.version_i_stage p WHERE p.stage_id=r.stage_id)) THEN RAISE EXCEPTION 'Missing historical pin'; END IF;
 IF has_function_privilege('authenticated','public.version_i_run_route(uuid,uuid,text,uuid[])','EXECUTE') OR has_function_privilege('anon','public.version_i_run_route(uuid,uuid,text,uuid[])','EXECUTE') THEN RAISE EXCEPTION 'Unexpected public RPC access'; END IF;
 RAISE NOTICE 'PASS disabled installation, historical reservations and RPC privileges';
END;
$test$;
ROLLBACK;
