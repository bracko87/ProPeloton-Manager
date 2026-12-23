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
