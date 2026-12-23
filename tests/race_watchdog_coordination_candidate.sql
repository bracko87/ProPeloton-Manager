-- Review candidate only; not a production migration.
-- Safe-mode retry ownership belongs to the checkpoint controller.
do $patch$
declare src text; anchor text := '    order by coalesce(sr.updated_at,sr.started_at,sr.created_at)';
begin
 select pg_get_functiondef('public.universal_race_stage_survival_recover_v1()'::regprocedure) into src;
 if strpos(src,'checkpoint_owner_guard_v3')>0 then return; end if;
 if (length(src)-length(replace(src,anchor,'')))/length(anchor)<>1
    or strpos(src,'hard_wall_clock_runtime_limit_exceeded')=0 then
   raise exception 'Unexpected watchdog definition';
 end if;
 execute replace(src,anchor,$guard$
      -- checkpoint_owner_guard_v3: do not send checkpoint-owned runs to primary retry.
      and not exists (
        select 1 from public.race_stage_safe_calculation_v1 sf
        where sf.stage_id=sr.stage_id and sf.simulation_run_id=sr.id
          and sf.status in ('pending','running')
          and (sf.step<9 or octet_length(sf.checkpoint_text)<12000000
            or exists(select 1 from public.race_safe_checkpoint_shards_v1 sh
              where sh.stage_id=sf.stage_id and sh.simulation_run_id=sf.simulation_run_id))
          and (
            (sf.status='running' and sf.lease_expires_at>clock_timestamp())
            or sf.updated_at>clock_timestamp()-interval '3 minutes'
          )
      )
$guard$||anchor);
end;
$patch$;
