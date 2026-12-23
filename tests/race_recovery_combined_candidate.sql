-- Combined review package. Run in isolated database only; not a production migration.

-- race_safe_owner_fence_candidate.sql
-- Review candidate only. Preserve existing hidden/authoritative result guards.
do $patch$
declare src text; anchor text:='  update public.race_stage_simulation_runs'||chr(10)||'  set status = ''failed'',';
begin
 select pg_get_functiondef('public.universal_race_stage_fail_calculation_v1(uuid,uuid,text,jsonb)'::regprocedure) into src;
 if strpos(src,'late_primary_safe_owner_guard_v2')>0 then return; end if;
 src := replace(src,chr(13)||chr(10),chr(10));
 if strpos(src,anchor)=0 or strpos(substring(src from strpos(src,anchor)+length(anchor)),anchor)>0 then raise exception 'Unexpected failure handler definition; anchor=%, source=%',anchor,src; end if;
 execute replace(src,anchor,$guard$
  -- late_primary_safe_owner_guard_v2
  if exists(select 1 from public.race_stage_safe_calculation_v1 sf
      where sf.stage_id=p_stage_id and sf.simulation_run_id=p_simulation_run_id
        and sf.status in ('pending','running'))
  then
    return jsonb_build_object('status','ignored_safe_mode_owned','stage_id',p_stage_id,'simulation_run_id',p_simulation_run_id);
  end if;
$guard$||anchor);
end;
$patch$;


-- race_watchdog_owner_guard_candidate.sql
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


-- race_safe_claim_fence_candidate.sql
-- Review candidate: preserve existing step 8/9 terminal handling and extend it to step 10.
DO $patch$
DECLARE src text; a text; b text;
BEGIN
 SELECT pg_get_functiondef('public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure) INTO src;
 src:=replace(src,chr(13)||chr(10),chr(10));
 IF strpos(src,'safe_claim_owner_fence_v1')>0 THEN RETURN; END IF;
 a:='  order by s.updated_at asc';
 b:=$guard$
    -- safe_claim_owner_fence_v1
    and exists (
      select 1 from public.race_stage_simulation_runs r
      join public.race_stage_automation_state a on a.stage_id=r.stage_id and a.simulation_run_id=r.id
      where r.id=s.simulation_run_id and r.stage_id=s.stage_id and r.status='running'
    )
    and not exists (
      select 1 from public.race_stage_calculation_quarantine_v1 q where q.stage_id=s.stage_id
    )
$guard$;
 IF strpos(src,a)=0 OR strpos(substring(src from strpos(src,a)+length(a)),a)>0 THEN RAISE EXCEPTION 'Unexpected claim selection'; END IF;
 src:=replace(src,a,b||a);
 a:='or (v_row.step=9 and v_row.step_attempt_count>=6) then';
 IF strpos(src,a)=0 THEN RAISE EXCEPTION 'Missing retry guard'; END IF;
 src:=replace(src,a,'or (v_row.step=9 and v_row.step_attempt_count>=6) or (v_row.step=10 and v_row.step_attempt_count>=3) then');
 a:='  if v_row.step=9 and v_row.step_attempt_count >= 6 then';
 IF strpos(src,a)=0 THEN RAISE EXCEPTION 'Missing terminal guard'; END IF;
 src:=replace(src,a,$terminal$
  if v_row.step=10 and v_row.step_attempt_count >= 3 then
    update public.race_stage_safe_calculation_v1
    set status='failed',lease_token=null,lease_expires_at=null,
        last_error='Step 10 retry budget exhausted; checkpoint preserved.',
        completed_at=clock_timestamp(),updated_at=clock_timestamp()
    where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    update public.race_stage_automation_state
    set last_status='recovering',last_error='Step 10 retry budget exhausted; checkpoint preserved.',
        last_checked_at=clock_timestamp(),updated_at=clock_timestamp(),
        details=coalesce(details,'{}'::jsonb)||jsonb_build_object('survival_phase','safe_step10_retry_exhausted','checkpoint_preserved',true)
    where stage_id=v_row.stage_id and simulation_run_id=v_row.simulation_run_id;
    return jsonb_build_object('status','retry_limit_handoff','stage_id',v_row.stage_id,'step',10,'attempts',v_row.step_attempt_count);
  end if;
$terminal$||a);
 EXECUTE src;
END;
$patch$;


-- race_missing_shards_repair_candidate.sql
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

