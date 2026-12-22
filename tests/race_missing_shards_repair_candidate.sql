-- Review candidate: no new cron jobs.
create or replace function public.universal_race_repair_missing_shards_v1()
returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare r record; repaired integer:=0; result jsonb;
begin
 for r in
  select sf.stage_id from public.race_stage_safe_calculation_v1 sf
  where sf.status in ('pending','running') and sf.step in (9,10)
    and (sf.lease_expires_at is null or sf.lease_expires_at<=clock_timestamp())
    and octet_length(sf.checkpoint_text)>=12000000
    and not exists(select 1 from public.race_safe_checkpoint_shards_v1 sh where sh.stage_id=sf.stage_id and sh.simulation_run_id=sf.simulation_run_id)
    and not exists(select 1 from public.race_stage_authoritative_runs a where a.stage_id=sf.stage_id)
  order by sf.updated_at limit 1 for update of sf skip locked
 loop
  result:=public.universal_race_stage_prepare_checkpoint_shards_v1(r.stage_id);
  if result->>'status'='prepared' then repaired:=repaired+1; end if;
 end loop;
 return repaired;
end $$;
revoke all on function public.universal_race_repair_missing_shards_v1() from public,anon,authenticated;
grant execute on function public.universal_race_repair_missing_shards_v1() to service_role;
-- Invoke from existing watchdog only after isolated validation.
