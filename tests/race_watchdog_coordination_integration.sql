\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'ppm_race_recovery_test' then raise exception 'Wrong database'; end if;
 if to_regclass('public.race_stage_safe_calculation_v1') is not null then raise exception 'Fixture database not empty'; end if;
end $$;
create table public.race_stage_safe_calculation_v1(stage_id uuid,simulation_run_id uuid,status text,step integer,checkpoint_text text,lease_expires_at timestamptz,updated_at timestamptz);
create table public.race_safe_checkpoint_shards_v1(stage_id uuid,simulation_run_id uuid);
create table public.watchdog_fixture_runs(id uuid,stage_id uuid,updated_at timestamptz,started_at timestamptz,created_at timestamptz);
create function public.universal_race_stage_survival_recover_v1() returns uuid[] language plpgsql as $$
declare result uuid[];
begin
 -- hard_wall_clock_runtime_limit_exceeded
 select array(select sr.id from public.watchdog_fixture_runs sr
 where true
    order by coalesce(sr.updated_at,sr.started_at,sr.created_at)) into result;
 return result;
end $$;
\ir race_watchdog_coordination_candidate.sql
do $$
declare s uuid:='00000000-0000-0000-0000-000000000001'; r uuid:='00000000-0000-0000-0000-000000000002';
begin
 insert into public.watchdog_fixture_runs values(r,s,now(),now(),now());
 insert into public.race_stage_safe_calculation_v1 values(s,r,'running',8,'{}',now()+interval '90 seconds',now());
 if cardinality(public.universal_race_stage_survival_recover_v1())<>0 then raise exception 'Active lease exposed'; end if;
 update public.race_stage_safe_calculation_v1 set lease_expires_at=now()-interval '1 second';
 if cardinality(public.universal_race_stage_survival_recover_v1())<>0 then raise exception 'Recent expired lease exposed'; end if;
 update public.race_stage_safe_calculation_v1 set updated_at=now()-interval '4 minutes';
 if cardinality(public.universal_race_stage_survival_recover_v1())<>1 then raise exception 'Abandoned run hidden'; end if;
 update public.race_stage_safe_calculation_v1 set status='pending',step=9,checkpoint_text=repeat('x',12000000),updated_at=now();
 if cardinality(public.universal_race_stage_survival_recover_v1())<>1 then raise exception 'Missing shards hidden'; end if;
 insert into public.race_safe_checkpoint_shards_v1 values(s,r);
 if cardinality(public.universal_race_stage_survival_recover_v1())<>0 then raise exception 'Prepared shards exposed'; end if;
 update public.race_stage_safe_calculation_v1 set status='failed';
 if cardinality(public.universal_race_stage_survival_recover_v1())<>1 then raise exception 'Failed run hidden'; end if;
 raise notice 'PASS watchdog ownership predicate: active, recent expired, abandoned, missing shards, prepared shards, failed';
end $$;
rollback;
