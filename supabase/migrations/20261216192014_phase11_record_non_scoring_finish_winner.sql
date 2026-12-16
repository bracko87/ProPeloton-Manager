-- Match the existing Phase 11 authority contract for a FINISH with no awards.
-- Only change the point INSERT. Preserve live fixes, grants, checks and run locking.
do $migration$
declare
  target regprocedure := 'public.universal_race_stage_finalize_core_survival_v1(uuid)'::regprocedure;
  original text := pg_get_functiondef(target);
  anchor constant text := $anchor$     or coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0) <> 0;$anchor$;
  replacement constant text := $patch$     or coalesce(nullif(row ->> 'bonusSecondsAwarded', '')::integer, 0) <> 0
  union all
  -- A non-scoring FINISH still needs one winner for authority validation.
  -- Use this run's official classified finisher, never replay order or a guessed rider.
  select sr.race_id, sr.stage_id, gate.id, sr.rider_id, sr.team_id, 1,
         0, 0, sr.rider_name_snapshot, sr.team_name_snapshot, clock_timestamp()
  from public.race_stage_results sr
  join public.race_stage_points gate on gate.stage_id = sr.stage_id
  where sr.stage_id = v_run.stage_id
    and sr.race_id = v_run.race_id
    and sr.simulation_run_id = v_run.id
    and sr.rank = 1 and sr.status = 'finished' and sr.rider_id is not null
    and upper(gate.point_type) = 'FINISH'
    and jsonb_array_length(gate.points_scheme) = 0
    and jsonb_array_length(gate.time_bonus_seconds) = 0;$patch$;
begin
  if strpos(original, replacement) > 0 then
    return;
  end if;
  if (select md5(prosrc) from pg_proc where oid = target) is distinct from '5d2adf0cb0050394eeabad895919512e'
     or array_length(string_to_array(original, anchor), 1) is distinct from 2 then
    raise exception 'Unexpected Phase 11 finalizer version. Review the point INSERT before applying.';
  end if;
  execute replace(original, anchor, replacement);
  if strpos(pg_get_functiondef(target), replacement) = 0 then
    raise exception 'Non-scoring finish change did not install';
  end if;
end;
$migration$;
