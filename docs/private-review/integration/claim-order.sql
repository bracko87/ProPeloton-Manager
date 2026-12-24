-- Minimal stand-ins for the two BEFORE INSERT gates. Only in disposable CI.
create function private.fixture_writer() returns trigger language plpgsql as $$
begin
  if current_setting('app.race_engine_writer_family',true) is distinct from 'typescript'
    or new.engine_version <> 'race_engine_ts_v1' or new.simulation_mode <> 'deterministic_road_race_v1'
  then raise exception 'writer rejected'; end if;
  return new;
end;
$$;
create trigger fixture_guard before insert on public.race_stage_simulation_runs
for each row execute function private.fixture_writer();

create function private.fixture_points() returns trigger language plpgsql as $$
begin
  perform 1 from public.race_stages where id=new.stage_id for update;
  if current_setting('fixture.points',true)='blocked' then raise exception 'points rejected'; end if;
  return new;
end;
$$;
create trigger fixture_points before insert on public.race_stage_simulation_runs
for each row execute function private.fixture_points();

create function private.fixture_claim(s uuid) returns text language plpgsql as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('phase11b_circuit_breaker:'||s::text,0));
  perform pg_advisory_xact_lock(hashtextextended('phase11b_claim:'||s::text,0));
  if exists(select from public.race_stage_simulation_runs where stage_id=s and status in ('running','completed'))
    then return 'already_claimed'; end if;
  perform set_config('app.race_engine_writer_family','typescript',true);
  insert into public.race_stage_simulation_runs(stage_id,race_id) values(s,s);
  return 'claimed';
end;
$$;

do $$
declare s uuid := gen_random_uuid();
begin
  insert into public.race_stages(id,race_id) values (s,s);
  begin
    perform set_config('app.race_engine_writer_family','legacy',true);
    insert into public.race_stage_simulation_runs(stage_id,race_id) values(s,s);
    raise exception 'writer bypassed';
  exception when raise_exception then
    if sqlerrm <> 'writer rejected' then raise; end if;
  end;
  begin
    perform set_config('fixture.points','blocked',true);
    perform private.fixture_claim(s);
    raise exception 'points bypassed';
  exception when raise_exception then
    if sqlerrm <> 'points rejected' then raise; end if;
  end;
  begin
    perform private.fixture_claim(s);
    raise exception 'force rollback';
  exception when raise_exception then
    if sqlerrm <> 'force rollback' then raise; end if;
  end;
  if exists(select from private.mountain_route_v1 where stage_id=s)
     or exists(select from private.mountain_run_v1 where stage_id=s)
     or exists(select from public.race_stage_simulation_runs where stage_id=s)
  then raise exception 'aborted claim leaked state'; end if;
end;
$$;
