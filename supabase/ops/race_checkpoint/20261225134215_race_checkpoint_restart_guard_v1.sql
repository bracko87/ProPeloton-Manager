-- Requires bounded_race_checkpoint_recovery_v1. Patch only the reviewed functions.
-- No data changes, extra cron jobs, new privileges or changes to race physics.
do $patch$
declare
  watchdog text := pg_get_functiondef('public.universal_race_stage_survival_recover_v1()'::regprocedure);
  worker text := pg_get_functiondef('public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure);
  anchor text := '    -- Hard wall-clock circuit breaker.';
  claim_anchor text := '  where s.status in (''pending'',''running'')';
  grace text := $guard$    -- The first watchdog tick after a database restart can precede the
    -- first worker tick. Protect genuine saved work for five minutes from
    -- startup. No clock or retry counters are reset, even on repeated ticks.
    if v_absolute_age < interval '30 minutes'
       and clock_timestamp() < pg_catalog.pg_postmaster_start_time() + interval '5 minutes'
       and exists (
         select 1 from public.race_stage_safe_calculation_v1 sf
         join public.race_stage_simulation_runs r on r.id=sf.simulation_run_id and r.stage_id=sf.stage_id
         join public.race_stage_automation_state a on a.stage_id=sf.stage_id and a.simulation_run_id=r.id
         where sf.stage_id=v_run.stage_id and sf.simulation_run_id=v_run.simulation_run_id
           and sf.status in ('pending','running') and sf.step between 1 and 10
           and octet_length(sf.checkpoint_text)>2
           and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
           and (r.result_summary_json->>'safe_checkpoint_progress_at')::timestamptz
             between pg_catalog.pg_postmaster_start_time()-interval '15 minutes' and pg_catalog.pg_postmaster_start_time()
           and not exists (select from public.race_stage_calculation_quarantine_v1 q where q.stage_id=sf.stage_id)
           and not exists (select from public.race_stage_results z where z.stage_id=sf.stage_id)
       ) then
      continue;
    end if;

$guard$;
  ownership text := $owner$
    -- Do not consume a retry for an invalid parent run or stale owner.
    and not exists (select from public.race_stage_calculation_quarantine_v1 q where q.stage_id=s.stage_id)
    and exists (
      select 1 from public.race_stage_simulation_runs r
      join public.race_stage_automation_state a on a.stage_id=r.stage_id and a.simulation_run_id=r.id
      where r.id=s.simulation_run_id and r.stage_id=s.stage_id
        and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
    )$owner$;
begin
  if md5(watchdog) <> '3f0fe580e9bf7b22b8610b4a9f65fddc'
     or md5(worker) <> '5f925c010d99b212895490c0946befc0'
     or cardinality(string_to_array(watchdog,anchor)) <> 2
     or cardinality(string_to_array(worker,claim_anchor)) <> 2 then
    raise exception 'Unexpected race recovery definitions. Review before applying.';
  end if;
  perform set_config('lock_timeout','3s',true);
  execute replace(watchdog,anchor,grace||anchor);
  execute replace(worker,claim_anchor,claim_anchor||ownership);
  if md5(pg_get_functiondef('public.universal_race_stage_survival_recover_v1()'::regprocedure)) <> '5789d463eea0ad84d2a6c24434e7344b'
     or md5(pg_get_functiondef('public.universal_race_stage_claim_safe_step_v2(text)'::regprocedure)) <> 'f5eb80cbe9866b579066f15538b600a8' then
    raise exception 'Installed race recovery definitions differ from tested revision';
  end if;
end
$patch$;
