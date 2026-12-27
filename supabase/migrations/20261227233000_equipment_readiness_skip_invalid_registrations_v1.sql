-- Skip invalid Auto Manager equipment registrations without aborting eligible teams.
-- Generated against the exact currently installed production function definition.
-- Guarded patch: abort if the deployed definition differs from the reviewed anchor.
DO $migration$
DECLARE
  v_definition text;
  v_expected text := " SELECT count(*) INTO v_scope\n FROM private.ppm_six_auto_teams_v1 cfg JOIN public.clubs c ON c.id=cfg.club_id\n WHERE cfg.enabled AND c.is_active AND c.deleted_at IS NULL\n AND c.is_ai=false AND c.club_type='main' AND c.parent_club_id IS NULL\n AND c.owner_user_id=cfg.owner_user_id;\n IF v_scope<>(SELECT count(*) FROM private.ppm_six_auto_teams_v1 WHERE enabled)\n THEN RAISE EXCEPTION 'Equipment readiness scope contains invalid or ineligible teams'; END IF;";
  v_replacement text := " SELECT count(*) INTO v_scope\n FROM private.ppm_six_auto_teams_v1 cfg JOIN public.clubs c ON c.id=cfg.club_id\n WHERE cfg.enabled AND c.is_active AND c.deleted_at IS NULL\n AND c.is_ai=false AND c.club_type='main' AND c.parent_club_id IS NULL\n AND c.owner_user_id=cfg.owner_user_id;\n\n -- Invalid enabled registrations are reported and skipped; they must not abort\n -- equipment readiness for otherwise eligible human main clubs.\n SELECT count(*),\n        coalesce(jsonb_agg(jsonb_build_object(\n          'club_id',cfg.club_id,\n          'team',c.name,\n          'reason',CASE\n            WHEN c.id IS NULL THEN 'missing_club'\n            WHEN c.deleted_at IS NOT NULL THEN 'deleted_or_liquidated'\n            WHEN NOT c.is_active THEN 'inactive'\n            WHEN c.is_ai THEN 'ai_team'\n            WHEN c.club_type<>'main' OR c.parent_club_id IS NOT NULL THEN 'not_main_club'\n            WHEN c.owner_user_id IS DISTINCT FROM cfg.owner_user_id THEN 'owner_mismatch'\n            ELSE 'ineligible'\n          END\n        ) ORDER BY cfg.club_id), '[]'::jsonb)\n   INTO v_skipped_count,v_skipped\n FROM private.ppm_six_auto_teams_v1 cfg\n LEFT JOIN public.clubs c ON c.id=cfg.club_id\n WHERE cfg.enabled\n   AND NOT coalesce(\n     c.id IS NOT NULL\n     AND c.is_active\n     AND c.deleted_at IS NULL\n     AND c.is_ai=false\n     AND c.club_type='main'\n     AND c.parent_club_id IS NULL\n     AND c.owner_user_id=cfg.owner_user_id,\n     false\n   );";
  v_definition_new text;
BEGIN
  SELECT pg_get_functiondef('private.ppm_eight_auto_equipment_readiness_v1(boolean)'::regprocedure)
    INTO v_definition;
  IF position(v_expected in v_definition)=0 THEN
    RAISE EXCEPTION 'Equipment readiness definition differs from reviewed production version; refusing patch';
  END IF;
  IF position('skipped_registrations' in v_definition)>0 THEN
    RAISE NOTICE 'Equipment readiness skip reporting already installed; no change';
    RETURN;
  END IF;
  v_definition_new := replace(v_definition, v_expected, v_replacement);
  v_definition_new := replace(v_definition_new,
    ' v_scope int;',
    ' v_scope int;' || E'\n v_skipped_count int:=0;' || E'\n v_skipped jsonb:=''[]''::jsonb;');
  v_definition_new := replace(v_definition_new,
    "RETURN jsonb_build_object('ok',true,'status','paused','purchases',0,'durable_purchases',0,'supply_purchases',0);",
    "RETURN jsonb_build_object('ok',true,'status','paused','purchases',0,'durable_purchases',0,'supply_purchases',0,'skipped_registrations',v_skipped_count,'skipped',v_skipped);");
  v_definition_new := replace(v_definition_new,
    "'spent_cash',v_total_cost,'events',v_events);",
    "'spent_cash',v_total_cost,'events',v_events,\n  'skipped_registrations',v_skipped_count,'skipped',v_skipped);");
  IF v_definition_new = v_definition THEN
    RAISE EXCEPTION 'Guarded equipment readiness patch produced no changes';
  END IF;
  EXECUTE v_definition_new;
END
$migration$;
