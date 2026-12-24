-- Only for an empty disposable Postgres cluster. Any existing role/schema stops setup.
\set ON_ERROR_STOP on
begin;
create role anon;
create role authenticated;
create role service_role;
create schema private;
create table public.race_stages(id uuid primary key,race_id uuid,stage_format text default 'road_race',
 terrain_type text default 'mountain',finish_type text default 'flat_finish',
 is_summit_finish boolean default false,weather_cancelled boolean default false);
create table public.race_stage_simulation_runs(id uuid primary key default gen_random_uuid(),
 stage_id uuid, race_id uuid, status text default 'running',engine_version text default 'race_engine_ts_v1',
 simulation_mode text default 'deterministic_road_race_v1',
 result_summary_json jsonb default '{"calculation_contract":"phase11b_claim_pending_v1"}');
create table public.race_stage_safe_calculation_v1(stage_id uuid);
create table public.race_stage_authoritative_runs(stage_id uuid);
create table public.race_safe_checkpoint_shards_v1(stage_id uuid);
create table public.race_stage_calculation_quarantine_v1(stage_id uuid);
create table public.race_stage_automation_state(stage_id uuid,attempt_count int,
 simulation_run_id uuid,last_started_at timestamptz,last_published_at timestamptz);
create table private.fixture_pilots(stage_id uuid);
create view public.race_engine_mountain_pilot_audit_v1 as select stage_id from private.fixture_pilots;
create function public.get_current_game_timestamp() returns timestamp language sql as
$$select timestamp '2000-01-26 07:15'$$;
create function public.race_stage_planned_start_game_at_v1(uuid) returns timestamp language sql as
$$select timestamp '2000-01-26 12:15'$$;
insert into public.race_stages(id,race_id) values(md5('legacy')::uuid,gen_random_uuid());
insert into public.race_stage_simulation_runs(stage_id,race_id) select id,race_id from public.race_stages;
\ir claim.sql
do $test$
declare
  scenario text;
  sid uuid;
  rid uuid;
  race uuid := gen_random_uuid();
  expected text;
  attempt integer;
  answer jsonb;
begin
  if has_function_privilege('authenticated','public.mountain_run_route_v1(uuid,uuid)','execute')
     or has_table_privilege('service_role','private.mountain_route_v1','update')
     then raise exception 'grant leak'; end if;
  foreach scenario in array array['new','legacy','disabled','summit','weather','safe','shard','official','late','pilot','flat','itt','quarantine','attempted','audit_only','unknown_attempts','previous_run','started','published'] loop
    sid := case when scenario='pilot' then '9c329adc-ccbf-45cf-8b5f-5b07604b341a'::uuid else md5(scenario)::uuid end;
    insert into public.race_stages(id,race_id,is_summit_finish,weather_cancelled,terrain_type,stage_format)
    values(sid,race,scenario='summit',scenario='weather',case when scenario='flat' then 'flat' else 'mountain' end,
      case when scenario='itt' then 'individual_time_trial' else 'road_race' end) on conflict do nothing;
    if scenario='audit_only' then insert into private.fixture_pilots values(sid); end if;
    if scenario='unknown_attempts' then insert into public.race_stage_automation_state values(sid,null); end if;
    if scenario='previous_run' then insert into public.race_stage_automation_state values(sid,0,gen_random_uuid()); end if;
    if scenario='started' then insert into public.race_stage_automation_state values(sid,0,null,now()); end if;
    if scenario='published' then insert into public.race_stage_automation_state values(sid,0,null,null,now()); end if;
    if scenario='safe' then insert into public.race_stage_safe_calculation_v1 values(sid); end if;
    if scenario='shard' then insert into public.race_safe_checkpoint_shards_v1 values(sid); end if;
    if scenario='official' then insert into public.race_stage_authoritative_runs values(sid); end if;
    if scenario='quarantine' then insert into public.race_stage_calculation_quarantine_v1 values(sid); end if;
    if scenario='attempted' then insert into public.race_stage_automation_state values(sid,1); end if;
    if scenario<>'disabled' then
      insert into private.mountain_approval_v1 values(sid,case when scenario='late' then timestamp '2000-01-26 08:00'
        else timestamp '2000-01-25' end,'2000-01-26 12:15');
    end if;
    expected := case when scenario='new' then 'mountain_rebalance_v1' else 'existing_routing' end;
    for attempt in 1..2 loop
      -- A later audit change cannot reroute either kind of existing decision.
      if attempt=2 and scenario='audit_only' then
        delete from private.fixture_pilots where stage_id=sid;
        insert into private.mountain_approval_v1 values(sid,'2000-01-25','2000-01-26 12:15');
      elsif attempt=2 and scenario='new' then
        insert into private.fixture_pilots values(sid);
      end if;
      insert into public.race_stage_simulation_runs(stage_id,race_id)
      select id,race_id from public.race_stages where id=sid returning id into rid;
      answer := public.mountain_run_route_v1(sid,rid);
      if (answer->>'lane') is distinct from expected or (answer->>'runId')::uuid is distinct from rid
        or public.mountain_run_route_v1(gen_random_uuid(),rid) is not null then
        raise exception 'routing failed % attempt %',scenario,attempt;
      end if;
      update public.race_stage_simulation_runs set status='failed' where id=rid;
      if public.mountain_run_route_v1(sid,rid) is not null then raise exception 'inactive run'; end if;
      delete from private.mountain_approval_v1 where stage_id=sid;
      if scenario='disabled' then insert into private.mountain_approval_v1 values(sid,'2000-01-25','2000-01-26 12:15'); end if;
    end loop;
  end loop;
end;
$test$;
rollback;
