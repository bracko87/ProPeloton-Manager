-- TRN-001 / TRN-002 REVIEW CANDIDATE. Not registered as a migration yet.
-- Guarded against the live function definitions inspected on 2026-12-15.
-- Forward-only; no historical rider rows, plans or balances are rewritten.
-- One atomic DO statement; any mismatched fingerprint aborts all changes.
-- Existing function identity, SECURITY DEFINER settings, ACLs and unrelated logic remain unchanged.
-- Specialist weight proposals preserve total progress budget, subject to owner approval.
DO $trn$
declare
  v_oid oid;
  v_source text;
  v_anchor text;
begin
  -- apply_focus_progress
  v_oid := 'public.apply_focus_progress(uuid,text,numeric)'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  if md5(v_source) <> 'a7e5b745b48656ed7491e3ebdd8a3565' then
    raise exception 'TRN patch preflight: apply_focus_progress differs from reviewed baseline';
  end if;
  v_anchor := $anchor$    else
      -- General training/camp: full value split equally across all 9 skills.$anchor$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN patch anchor mismatch: apply_focus_progress';
  end if;
  execute replace(v_source, v_anchor, $replacement$    when 'endurance' then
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
      -- General training/camp: full value split equally across all 9 skills.$replacement$);

  -- process_daily_coach_regular_training_v1
  v_oid := 'public.process_daily_coach_regular_training_v1(date)'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  if md5(v_source) <> 'cf1b948e0f983eae69c03acc85f0942b' then
    raise exception 'TRN patch preflight: process_daily_coach_regular_training_v1 differs from reviewed baseline';
  end if;
  v_anchor := $anchor$    v_activity_type := 'training';$anchor$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN patch anchor mismatch: process_daily_coach_regular_training_v1';
  end if;
  execute replace(v_source, v_anchor, $replacement$    -- TRN-001: a requested recovery intensity always means recovery, not hard training.
    -- Keep Day Off as the stronger explicit rest choice. Normalize to the existing
    -- recovery/normal activity contract (zero load, no development, recovery bonus).
    if v_resolved_intensity = 'recovery' and v_focus_code <> 'day_off' then
      v_focus_code := 'recovery';
      v_resolved_intensity := 'normal';
    end if;

    v_activity_type := 'training';$replacement$);

  -- process_daily_regular_training_base_head_coach_v1
  v_oid := 'public.process_daily_regular_training_base_head_coach_v1()'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  if md5(v_source) <> '19dadea590659b3c04dd02b1aa129d15' then
    raise exception 'TRN patch preflight: process_daily_regular_training_base_head_coach_v1 differs from reviewed baseline';
  end if;
  v_anchor := $anchor$    v_activity_type := 'training';$anchor$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN patch anchor mismatch: process_daily_regular_training_base_head_coach_v1';
  end if;
  execute replace(v_source, v_anchor, $replacement$    -- TRN-001: a requested recovery intensity always means recovery, not hard training.
    -- Keep Day Off as the stronger explicit rest choice. Normalize to the existing
    -- recovery/normal activity contract (zero load, no development, recovery bonus).
    if v_resolved_intensity = 'recovery' and v_focus_code <> 'day_off' then
      v_focus_code := 'recovery';
      v_resolved_intensity := 'normal';
    end if;

    v_activity_type := 'training';$replacement$);
  -- TRN-001 downstream: an explicit regular recovery activity is not a legacy race day.
  v_oid := 'public.process_daily_fatigue()'::regprocedure;
  v_source := replace(pg_get_functiondef(v_oid), chr(13), '');
  if md5(v_source) <> '7bed556c59758ce1af2f1a90c4077e51' then
    raise exception 'TRN patch preflight: process_daily_fatigue differs from reviewed baseline';
  end if;
  v_anchor := $anchor$    if coalesce(r.participated, false) = true and v_explicit_load = 0 then$anchor$;
  if (length(v_source)-length(replace(v_source,v_anchor,'')))/length(v_anchor) <> 1 then
    raise exception 'TRN patch anchor mismatch: process_daily_fatigue';
  end if;
  execute replace(v_source, v_anchor, $replacement$    -- TRN-001: zero-load regular recovery is intentional, not legacy participation.
    if coalesce(r.participated, false) = true and v_explicit_load = 0
       and not (r.activity_source is not distinct from 'regular_training'
                and r.activity_type is not distinct from 'recovery') then$replacement$);
end;
$trn$;
