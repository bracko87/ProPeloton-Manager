-- Keep audited training-only recovery separate from normal weekly processing.
DO $migration$
DECLARE
  v_definition text;
  v_needle text := '-- weekly_development_timeline_guard_v1';
BEGIN
  SELECT pg_get_functiondef('public.process_weekly_rider_development_for_window(date,date,boolean)'::regprocedure) INTO v_definition;
  IF strpos(v_definition, '-- weekly_historical_replay_safety_v1') > 0 THEN RETURN; END IF;
  IF (length(v_definition)-length(replace(v_definition,v_needle,'')))/length(v_needle) <> 1 THEN
    RAISE EXCEPTION 'Unexpected weekly development function definition';
  END IF;
  EXECUTE replace(v_definition,v_needle,$patch$-- weekly_historical_replay_safety_v1
  if p_week_start in (date '2000-01-03',date '2000-01-10',date '2000-01-17')
     and exists (
       select 1 from public.season_transition_timeline_history_v1 t
       join public.weekly_rider_development_log l on l.processed_at < t.opened_at
       where t.closed_at is null
         and t.timeline_id = '6080c5c5-0ba2-4767-a5bd-3f0de7866135'::uuid
         and l.week_start_date = p_week_start and l.week_end_date = p_week_end
     ) then
    raise exception 'Historical training-only recovery required';
  end if;
  -- weekly_development_timeline_guard_v1$patch$);
END;
$migration$;
