\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() <> 'ppm_race_recovery_test' then raise exception 'Isolated recovery database required'; end if;
end $$;
create schema recovery_fixture;
create table if not exists public.race_stage_safe_calculation_v1(stage_id uuid,simulation_run_id uuid,status text,step integer,checkpoint_text text,lease_expires_at timestamptz,updated_at timestamptz);
create table if not exists public.race_stage_simulation_runs(id uuid,stage_id uuid,status text);
create or replace function public.universal_race_stage_fail_calculation_v1(p_stage_id uuid,p_simulation_run_id uuid,p_error text,p_error_details jsonb)
returns jsonb language plpgsql as $$
begin
  update public.race_stage_simulation_runs
  set status = 'failed',
      id=id where id=p_simulation_run_id;
  return jsonb_build_object('status','failed_recorded');
end $$;
\ir race_safe_owner_fence_candidate.sql
do $$
declare s uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); result jsonb;
begin
 insert into public.race_stage_safe_calculation_v1(stage_id,simulation_run_id,status) values(s,r,'pending');
 result:=public.universal_race_stage_fail_calculation_v1(s,r,'late primary error','{}');
 if result->>'status' is distinct from 'ignored_safe_mode_owned' then raise exception 'Pending checkpoint fence failed'; end if;
 update public.race_stage_safe_calculation_v1 set status='running' where stage_id=s;
 result:=public.universal_race_stage_fail_calculation_v1(s,r,'watchdog','{"reason":"hard_wall_clock_runtime_limit_exceeded"}');
 if result->>'status' is distinct from 'ignored_safe_mode_owned' then raise exception 'Running checkpoint fence failed'; end if;
 update public.race_stage_safe_calculation_v1 set status='failed' where stage_id=s;
 result:=public.universal_race_stage_fail_calculation_v1(s,r,'terminal error','{}');
 if result->>'status' is distinct from 'failed_recorded' then raise exception 'Terminal failure blocked'; end if;
 raise notice 'PASS pending, running and terminal ownership fence';
end $$;
rollback;
