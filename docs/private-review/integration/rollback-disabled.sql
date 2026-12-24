-- Pre-activation only. Restore all original workers and drain patched invocations first.
begin;
set local lock_timeout='2s';
set local statement_timeout='15s';
lock table public.race_stage_simulation_runs in access exclusive mode;
lock table private.mountain_approval_v1,private.mountain_route_v1,private.mountain_run_v1 in access exclusive mode;
do $guard$
begin
  if not exists(select from pg_constraint where conrelid='private.mountain_approval_v1'::regclass
                and conname='rollout_disabled' and convalidated)
    or exists(select from private.mountain_approval_v1)
    or exists(select from private.mountain_route_v1 where candidate)
  then raise exception 'Cannot uninstall after rollout. Preserve all recovery pins.'; end if;
end;
$guard$;
drop trigger pin_mountain_claim_v1 on public.race_stage_simulation_runs;
drop function private.pin_mountain_claim_v1();
drop function public.mountain_run_route_v1(uuid,uuid);
drop table private.mountain_run_v1;
drop table private.mountain_route_v1;
drop table private.mountain_approval_v1;
commit;
