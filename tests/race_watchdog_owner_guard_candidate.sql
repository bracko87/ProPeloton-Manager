-- Review candidate only; not a production migration.
-- Safe-mode retry ownership belongs to the checkpoint controller.
do $patch$
declare src text; anchor text := '    order by coalesce(sr.updated_at,sr.started_at,sr.created_at)';
begin
 select replace(pg_get_functiondef('public.universal_race_stage_survival_recover_v1()'::regprocedure),chr(13)||chr(10),chr(10)) into src;
 if strpos(src,'checkpoint_owner_guard_v4')>0 then return; end if;
 if (length(src)-length(replace(src,anchor,'')))/length(anchor)<>1
    or strpos(src,'hard_wall_clock_runtime_limit_exceeded')=0 then
   raise exception 'Unexpected watchdog definition';
 end if;
 execute replace(src,anchor,$guard$
      -- checkpoint_owner_guard_v4: do not send checkpoint-owned runs to primary retry.
      and not exists (
        select 1 from public.race_stage_safe_calculation_v1 sf
        where sf.stage_id=sr.stage_id and sf.simulation_run_id=sr.id
          and sf.status in ('pending','running')
      )
$guard$||anchor);
end;
$patch$;
