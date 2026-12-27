-- Fix equipment readiness when enabled Auto Manager registrations are stale/ineligible.
-- Guarded against the exact production function version inspected on 2026-12-27.
DO $migration$
DECLARE
  v_definition text;
  v_expected text := $expected$ SELECT count(*) INTO v_scope
 FROM private.ppm_six_auto_teams_v1 cfg JOIN public.clubs c ON c.id=cfg.club_id
 WHERE cfg.enabled AND c.is_active AND c.deleted_at IS NULL
 AND c.is_ai=false AND c.club_type='main' AND c.parent_club_id IS NULL
 AND c.owner_user_id=cfg.owner_user_id;
 IF v_scope<>(SELECT count(*) FROM private.ppm_six_auto_teams_v1 WHERE enabled)
 THEN RAISE EXCEPTION 'Equipment readiness scope contains invalid or ineligible teams'; END IF;$expected$;
  v_replacement text := $replacement$ SELECT count(*) INTO v_scope
 FROM private.ppm_six_auto_teams_v1 cfg JOIN public.clubs c ON c.id=cfg.club_id
 WHERE cfg.enabled AND c.is_active AND c.deleted_at IS NULL
 AND c.is_ai=false AND c.club_type='main' AND c.parent_club_id IS NULL
 AND c.owner_user_id=cfg.owner_user_id;

 -- Invalid enabled registrations are reported and skipped; they must not abort
 -- equipment readiness for otherwise eligible human main clubs.
 SELECT count(*),
        coalesce(jsonb_agg(jsonb_build_object(
          'club_id',cfg.club_id,
          'team',c.name,
          'reason',CASE
            WHEN c.id IS NULL THEN 'missing_club'
            WHEN c.deleted_at IS NOT NULL THEN 'deleted_or_liquidated'
            WHEN NOT c.is_active THEN 'inactive'
            WHEN c.is_ai THEN 'ai_team'
            WHEN c.club_type<>'main' OR c.parent_club_id IS NOT NULL THEN 'not_main_club'
            WHEN c.owner_user_id IS DISTINCT FROM cfg.owner_user_id THEN 'owner_mismatch'
            ELSE 'ineligible'
          END
        ) ORDER BY cfg.club_id), '[]'::jsonb)
   INTO v_skipped_count,v_skipped
 FROM private.ppm_six_auto_teams_v1 cfg
 LEFT JOIN public.clubs c ON c.id=cfg.club_id
 WHERE cfg.enabled
   AND NOT coalesce(
     c.id IS NOT NULL
     AND c.is_active
     AND c.deleted_at IS NULL
     AND c.is_ai=false
     AND c.club_type='main'
     AND c.parent_club_id IS NULL
     AND c.owner_user_id=cfg.owner_user_id,
     false
   );$replacement$;
  v_definition_new text;
  v_guard_pattern text;
  v_guard_matches int;
BEGIN
  SELECT pg_get_functiondef('private.ppm_eight_auto_equipment_readiness_v1(boolean)'::regprocedure)
    INTO v_definition;

  IF position('skipped_registrations' in v_definition)>0 THEN
    RAISE NOTICE 'Equipment readiness skip reporting already installed; no change';
    RETURN;
  END IF;

  -- Match the reviewed SQL tokens, allowing only whitespace differences.
  v_guard_pattern := $pattern$[[:space:]]+SELECT[[:space:]]+count\(\*\)[[:space:]]+INTO[[:space:]]+v_scope[[:space:]]+FROM[[:space:]]+private\.ppm_six_auto_teams_v1[[:space:]]+cfg[[:space:]]+JOIN[[:space:]]+public\.clubs[[:space:]]+c[[:space:]]+ON[[:space:]]+c\.id=cfg\.club_id[[:space:]]+WHERE[[:space:]]+cfg\.enabled[[:space:]]+AND[[:space:]]+c\.is_active[[:space:]]+AND[[:space:]]+c\.deleted_at[[:space:]]+IS[[:space:]]+NULL[[:space:]]+AND[[:space:]]+c\.is_ai=false[[:space:]]+AND[[:space:]]+c\.club_type='main'[[:space:]]+AND[[:space:]]+c\.parent_club_id[[:space:]]+IS[[:space:]]+NULL[[:space:]]+AND[[:space:]]+c\.owner_user_id=cfg\.owner_user_id;[[:space:]]+IF[[:space:]]+v_scope<>\(SELECT[[:space:]]+count\(\*\)[[:space:]]+FROM[[:space:]]+private\.ppm_six_auto_teams_v1[[:space:]]+WHERE[[:space:]]+enabled\)[[:space:]]+THEN[[:space:]]+RAISE[[:space:]]+EXCEPTION[[:space:]]+'Equipment readiness scope contains invalid or ineligible teams';[[:space:]]+END[[:space:]]+IF;$pattern$;
  SELECT count(*) INTO v_guard_matches FROM regexp_matches(v_definition,v_guard_pattern,'g');
  IF v_guard_matches<>1 THEN
    RAISE EXCEPTION 'Equipment readiness guard differs from reviewed version (matches: %); refusing patch',v_guard_matches;
  END IF;
  IF position(' v_scope int;' in v_definition)=0
     OR position($check_paused$RETURN jsonb_build_object('ok',true,'status','paused','purchases',0,'durable_purchases',0,'supply_purchases',0);$check_paused$ in v_definition)=0
     OR position($check_final$'spent_cash',v_total_cost,'events',v_events);$check_final$ in v_definition)=0 THEN
    RAISE EXCEPTION 'Equipment readiness return or declaration anchor differs; refusing patch';
  END IF;
  v_definition_new := regexp_replace(v_definition,v_guard_pattern,E'\n'||v_replacement);
  v_definition_new := replace(v_definition_new,
    ' v_scope int;',
    ' v_scope int;' || E'\n v_skipped_count int:=0;' || E'\n v_skipped jsonb:=''[]''::jsonb;');
  v_definition_new := replace(v_definition_new,
    $paused_old$RETURN jsonb_build_object('ok',true,'status','paused','purchases',0,'durable_purchases',0,'supply_purchases',0);$paused_old$,
    $paused_new$RETURN jsonb_build_object('ok',true,'status','paused','purchases',0,'durable_purchases',0,'supply_purchases',0,'skipped_registrations',v_skipped_count,'skipped',v_skipped);$paused_new$);
  v_definition_new := replace(v_definition_new,
    $final_old$'spent_cash',v_total_cost,'events',v_events);$final_old$,
    $final_new$'spent_cash',v_total_cost,'events',v_events,
  'skipped_registrations',v_skipped_count,'skipped',v_skipped);$final_new$);

  IF v_definition_new=v_definition THEN
    RAISE EXCEPTION 'Guarded equipment readiness patch produced no changes';
  END IF;
  EXECUTE v_definition_new;
END
$migration$;
