\set ON_ERROR_STOP on
begin;
do $$ begin if current_database()<>'ppm_race_recovery_test' then raise exception 'Isolated database required'; end if; end $$;
create table if not exists public.race_stage_safe_calculation_v1(stage_id uuid,simulation_run_id uuid,status text,step integer,checkpoint_text text,lease_expires_at timestamptz,updated_at timestamptz);
create table if not exists public.race_safe_checkpoint_shards_v1(stage_id uuid,simulation_run_id uuid);
create table if not exists public.race_stage_authoritative_runs(stage_id uuid);
create or replace function public.universal_race_stage_prepare_checkpoint_shards_v1(p_stage_id uuid) returns jsonb language plpgsql as $$
begin
 insert into public.race_safe_checkpoint_shards_v1(stage_id,simulation_run_id) select stage_id,simulation_run_id from public.race_stage_safe_calculation_v1 where stage_id=p_stage_id;
 return '{"status":"prepared"}'::jsonb;
end $$;
do $roles$
declare r text;
begin
 foreach r in array array['anon','authenticated','service_role'] loop
  if not exists(select 1 from pg_roles where rolname=r) then execute format('create role %I nologin',r); end if;
 end loop;
end;
$roles$;
\ir race_missing_shards_repair_candidate.sql
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); d uuid:=gen_random_uuid(); e uuid:=gen_random_uuid(); payload text:=repeat('x',12000000);
begin
 insert into public.race_stage_safe_calculation_v1(stage_id,simulation_run_id,status,step,checkpoint_text,lease_expires_at,updated_at) values
 (a,gen_random_uuid(),'pending',9,payload,null,now()-interval '2 minutes'),
 (b,gen_random_uuid(),'running',10,payload,now()-interval '1 minute',now()),
 (c,gen_random_uuid(),'running',9,payload,now()+interval '1 minute',now()),
 (d,gen_random_uuid(),'pending',9,payload,null,now()),
 (e,gen_random_uuid(),'failed',9,payload,null,now());
 insert into public.race_stage_authoritative_runs(stage_id) values(d);
 if public.universal_race_repair_missing_shards_v1()<>1 then raise exception 'First repair failed'; end if;
 if not exists(select 1 from public.race_safe_checkpoint_shards_v1 where stage_id=a) then raise exception 'Oldest checkpoint not repaired'; end if;
 if public.universal_race_repair_missing_shards_v1()<>1 then raise exception 'Second repair failed'; end if;
 if public.universal_race_repair_missing_shards_v1()<>0 then raise exception 'Ineligible checkpoint repaired'; end if;
 if exists(select 1 from public.race_safe_checkpoint_shards_v1 where stage_id in(c,d,e)) then raise exception 'Protected checkpoint changed'; end if;
 raise notice 'PASS missing shard eligibility, bounded repair, active lease and published result protection';
end $$;
rollback;
