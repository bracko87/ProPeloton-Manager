-- Review package. Run as one transaction only after target verification.
begin;
set local lock_timeout='2s';
set local statement_timeout='15s';
do $pre$
begin
  if to_regnamespace('private') is null or
     to_regprocedure('public.get_current_game_timestamp()') is null or
     to_regprocedure('public.race_stage_planned_start_game_at_v1(uuid)') is null
  then raise exception 'Missing scheduler prerequisites'; end if;
  -- Resolve every protection dependency even with no approved stages.
  perform s.id,s.race_id,s.stage_format,s.terrain_type,s.finish_type,s.is_summit_finish,s.weather_cancelled
    from public.race_stages s limit 0;
  perform stage_id from public.race_engine_mountain_pilot_audit_v1 limit 0;
  perform stage_id from public.race_stage_authoritative_runs limit 0;
  perform stage_id from public.race_stage_safe_calculation_v1 limit 0;
  perform stage_id from public.race_safe_checkpoint_shards_v1 limit 0;
  perform stage_id from public.race_stage_calculation_quarantine_v1 limit 0;
  perform stage_id,attempt_count,simulation_run_id,last_started_at,last_published_at
    from public.race_stage_automation_state limit 0;
  perform id,stage_id,race_id,status,engine_version,simulation_mode,result_summary_json
    from public.race_stage_simulation_runs limit 0;
end;
$pre$;
lock table public.race_stage_simulation_runs in share row exclusive mode;
create table private.mountain_approval_v1 (
  stage_id uuid primary key,
  activate_at timestamp not null,
  expected_start timestamp not null check (expected_start >= activate_at)
);
create table private.mountain_route_v1 (
  stage_id uuid primary key,
  candidate boolean not null,
  source_sha text,
  check (case when candidate then source_sha is not distinct from
    '6a510b0bfbb842856f471624f157807f1d3aa731' else source_sha is null end)
);
create table private.mountain_run_v1 (
  run_id uuid primary key,
  stage_id uuid not null references private.mountain_route_v1(stage_id)
);
revoke all on private.mountain_approval_v1, private.mountain_route_v1,
  private.mountain_run_v1 from public, anon, authenticated, service_role;

insert into private.mountain_route_v1(stage_id,candidate)
select distinct stage_id,false from public.race_stage_simulation_runs where stage_id is not null;
insert into private.mountain_run_v1(run_id,stage_id)
select id,stage_id from public.race_stage_simulation_runs where stage_id is not null;

create function private.pin_mountain_claim_v1() returns trigger
language plpgsql security definer set search_path = pg_catalog, pg_temp as $fn$
declare
  eligible boolean := false;
  game_now timestamp;
begin
  if new.stage_id is null then return new; end if;
  -- Phase 11B already holds the stage lock before point preparation.
  -- Never wait on that advisory lock after BEFORE INSERT has taken row locks.
  -- The unique stage key arbitrates competing inserts from other writers.
  if not exists (select from private.mountain_route_v1 where stage_id=new.stage_id) then
    if new.status='running' and new.engine_version='race_engine_ts_v1'
       and new.simulation_mode='deterministic_road_race_v1'
       and new.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
       and exists (select from private.mountain_approval_v1 where stage_id=new.stage_id) then
      game_now := public.get_current_game_timestamp()::timestamp;
      select exists (
        select from private.mountain_approval_v1 a
        join public.race_stages s on s.id=a.stage_id
        where a.stage_id=new.stage_id and s.race_id=new.race_id
          and a.activate_at<=game_now and a.expected_start>game_now
          and a.expected_start=public.race_stage_planned_start_game_at_v1(s.id)::timestamp
          and s.stage_format='road_race' and s.terrain_type='mountain'
          and s.finish_type='flat_finish' and s.is_summit_finish is false
          and s.weather_cancelled is false
          -- Any audit membership takes precedence, including incomplete rows.
          and not exists (select from public.race_engine_mountain_pilot_audit_v1 p where p.stage_id=s.id)
          -- Keep the worker-pinned mountain and breakaway exclusions too.
          and s.id not in (
            '0885f370-5082-4bbe-994f-3938f00b7b11',
            '17a68003-e433-4927-ab0b-c62c57aebc7b',
            '1f651095-bea0-4e3b-a0f5-d45c9159de92',
            '335708f7-d56a-4816-9068-38399e8f74e3',
            '5523cf76-8fd4-4a12-ab28-7f285c9829ff',
            '62c7ca62-b6aa-470f-bf32-0822f64849c0',
            '7f69e552-b116-453c-bf55-16ef655ea021',
            '8a320efa-36af-40ab-b106-0af6e4a9ff31',
            '9c329adc-ccbf-45cf-8b5f-5b07604b341a',
            'a448f8a2-7c9a-426f-8482-d098de506bdb',
            'dd6681d1-e565-43f3-8449-0bb203b0eb07',
            'e00c9ead-91fd-41ce-95f0-de3e4d241e16',
            'eb74b4c3-1930-4c90-9092-1cd964c138aa',
            'fbe8548d-19c6-4c1b-a8cb-dc8e2bf52dc9'
          )
          and not exists (select from public.race_stage_simulation_runs r where r.stage_id=s.id and r.id<>new.id)
          and not exists (select from public.race_stage_authoritative_runs r where r.stage_id=s.id)
          and not exists (select from public.race_stage_safe_calculation_v1 r where r.stage_id=s.id)
          and not exists (select from public.race_safe_checkpoint_shards_v1 r where r.stage_id=s.id)
          and not exists (select from public.race_stage_calculation_quarantine_v1 r where r.stage_id=s.id)
          and not exists (select from public.race_stage_automation_state r where r.stage_id=s.id and (r.attempt_count is distinct from 0 or r.simulation_run_id is not null
            or r.last_started_at is not null or r.last_published_at is not null))
      ) into eligible;
    end if;
    insert into private.mountain_route_v1 values
      (new.stage_id,eligible,case when eligible then '6a510b0bfbb842856f471624f157807f1d3aa731' end)
      on conflict (stage_id) do nothing;
  end if;
  insert into private.mountain_run_v1 values(new.id,new.stage_id);
  return new;
end;
$fn$;
revoke all on function private.pin_mountain_claim_v1() from public,anon,authenticated,service_role;
create trigger pin_mountain_claim_v1 after insert on public.race_stage_simulation_runs
for each row execute function private.pin_mountain_claim_v1();

create function public.mountain_run_route_v1(p_stage_id uuid,p_run_id uuid)
returns jsonb language sql stable security definer set search_path = pg_catalog, pg_temp as $fn$
  select jsonb_build_object('stageId',d.stage_id,'runId',m.run_id,
    'lane',case when d.candidate then 'mountain_rebalance_v1' else 'existing_routing' end,
    'sourceCommit',d.source_sha)
  from private.mountain_run_v1 m join private.mountain_route_v1 d using(stage_id)
  join public.race_stage_simulation_runs r on r.id=m.run_id and r.stage_id=m.stage_id
  where m.run_id=p_run_id and m.stage_id=p_stage_id and r.status='running'
$fn$;
revoke all on function public.mountain_run_route_v1(uuid,uuid) from public,anon,authenticated;
grant execute on function public.mountain_run_route_v1(uuid,uuid) to service_role;

-- Require a separate reviewed change before any approval can be inserted.
alter table private.mountain_approval_v1 add constraint rollout_disabled check(false);
alter table private.mountain_approval_v1 enable row level security;
alter table private.mountain_route_v1 enable row level security;
alter table private.mountain_run_v1 enable row level security;
do $verify$
begin
  if exists(select from private.mountain_route_v1 where candidate)
    or exists(select from public.race_stage_simulation_runs r where r.stage_id is not null
      and not exists(select from private.mountain_run_v1 b where b.run_id=r.id and b.stage_id=r.stage_id))
    or has_function_privilege('anon','public.mountain_run_route_v1(uuid,uuid)','execute')
    or has_function_privilege('authenticated','public.mountain_run_route_v1(uuid,uuid)','execute')
    or not has_function_privilege('service_role','public.mountain_run_route_v1(uuid,uuid)','execute')
  then raise exception 'Routing verification failed'; end if;
end;
$verify$;
commit;
