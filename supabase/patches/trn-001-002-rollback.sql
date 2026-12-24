-- Emergency rollback candidate. Restore only the four reviewed function changes.
-- Refuses to proceed if any function has been changed after TRN installation.
-- Does not rewind rider activities or progress already processed.
DO $rollback$
declare
  v_oid oid;
  v_source text;
  v_anchor text;
  v_restored text;
begin
  v_oid := 'public.apply_focus_progress(uuid,text,numeric)'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  v_anchor := $patched$    when 'endurance' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.09);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.40);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.09);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.12);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.04);

    when 'resistance' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.09);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.09);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.14);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.07);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.07);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.40);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.03);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.03);

    when 'race_iq' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.06);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.09);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.07);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.40);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.16);

    when 'teamwork' then
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'sprint', p_total_value * 0.04);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'climbing', p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'time_trial', p_total_value * 0.05);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'endurance', p_total_value * 0.11);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'flat', p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'recovery', p_total_value * 0.07);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'resistance', p_total_value * 0.08);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'race_iq', p_total_value * 0.10);
      perform public.add_rider_attribute_progress_delta(p_rider_id, 'teamwork', p_total_value * 0.40);

    else
      -- General training/camp: full value split equally across all 9 skills.$patched$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN rollback: patched block missing or ambiguous in public.apply_focus_progress(uuid,text,numeric)';
  end if;
  v_restored := replace(v_source, v_anchor, $original$    else
      -- General training/camp: full value split equally across all 9 skills.$original$);
  if md5(v_restored) <> 'a7e5b745b48656ed7491e3ebdd8a3565' then
    raise exception 'TRN rollback: unrelated function changes detected in public.apply_focus_progress(uuid,text,numeric)';
  end if;
  execute v_restored;

  v_oid := 'public.process_daily_coach_regular_training_v1(date)'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  v_anchor := $patched$    -- TRN-001: a requested recovery intensity always means recovery, not hard training.
    -- Keep Day Off as the stronger explicit rest choice. Normalize to the existing
    -- recovery/normal activity contract (zero load, no development, recovery bonus).
    if v_resolved_intensity = 'recovery' and v_focus_code <> 'day_off' then
      v_focus_code := 'recovery';
      v_resolved_intensity := 'normal';
    end if;

    v_activity_type := 'training';$patched$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN rollback: patched block missing or ambiguous in public.process_daily_coach_regular_training_v1(date)';
  end if;
  v_restored := replace(v_source, v_anchor, $original$    v_activity_type := 'training';$original$);
  if md5(v_restored) <> 'cf1b948e0f983eae69c03acc85f0942b' then
    raise exception 'TRN rollback: unrelated function changes detected in public.process_daily_coach_regular_training_v1(date)';
  end if;
  execute v_restored;

  v_oid := 'public.process_daily_regular_training_base_head_coach_v1()'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  v_anchor := $patched$    -- TRN-001: a requested recovery intensity always means recovery, not hard training.
    -- Keep Day Off as the stronger explicit rest choice. Normalize to the existing
    -- recovery/normal activity contract (zero load, no development, recovery bonus).
    if v_resolved_intensity = 'recovery' and v_focus_code <> 'day_off' then
      v_focus_code := 'recovery';
      v_resolved_intensity := 'normal';
    end if;

    v_activity_type := 'training';$patched$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN rollback: patched block missing or ambiguous in public.process_daily_regular_training_base_head_coach_v1()';
  end if;
  v_restored := replace(v_source, v_anchor, $original$    v_activity_type := 'training';$original$);
  if md5(v_restored) <> '19dadea590659b3c04dd02b1aa129d15' then
    raise exception 'TRN rollback: unrelated function changes detected in public.process_daily_regular_training_base_head_coach_v1()';
  end if;
  execute v_restored;

  v_oid := 'public.process_daily_fatigue()'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  v_anchor := $patched$    -- TRN-001: zero-load regular recovery is intentional, not legacy participation.
    if coalesce(r.participated, false) = true and v_explicit_load = 0
       and not (r.activity_source is not distinct from 'regular_training'
                and r.activity_type is not distinct from 'recovery') then$patched$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN rollback: patched block missing or ambiguous in public.process_daily_fatigue()';
  end if;
  v_restored := replace(v_source, v_anchor, $original$    if coalesce(r.participated, false) = true and v_explicit_load = 0 then$original$);
  if md5(v_restored) <> '7bed556c59758ce1af2f1a90c4077e51' then
    raise exception 'TRN rollback: unrelated function changes detected in public.process_daily_fatigue()';
  end if;
  execute v_restored;
end;
$rollback$;
