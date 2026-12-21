-- REVIEW ONLY. Not a production migration. Install and test in isolation.
begin;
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
commit;
