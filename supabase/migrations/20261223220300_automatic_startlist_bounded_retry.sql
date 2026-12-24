-- Retry only recognized optional resource failures with a finite bound.
CREATE OR REPLACE FUNCTION private.complete_regular_race_lineup_v1(p_entry_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
DECLARE
  e record; prep public.race_preparations%rowtype;
  eligible uuid[]; chosen uuid[]; retained int; added int; target_count int;
  result jsonb; old_squad text:=current_setting('app.race_prep_participating_club_id',true);
  old_role text:=current_setting('request.jwt.claim.role',true);
  v_leader uuid; v_asset_table text; v_asset record; v_replacement uuid; v_snapshot jsonb;
BEGIN
  SELECT rte.*,r.name race_name,r.start_date::date starts,r.end_date::date ends,
         rr.min_riders_per_team min_riders,rr.max_riders_per_team max_riders,
         rr.rider_submission_deadline deadline,c.owner_user_id
  INTO e FROM public.race_team_entries rte JOIN public.races r ON r.id=rte.race_id
  JOIN public.race_entry_rules rr ON rr.race_id=rte.race_id
  JOIN public.clubs c ON c.id=rte.club_id
  WHERE rte.id=p_entry_id AND rte.status='accepted' AND rte.entry_source='user'
    AND NOT rte.is_ai_filler AND rte.missed_startlist_at IS NULL
    AND c.owner_user_id IS NOT NULL AND c.deleted_at IS NULL AND c.is_active
    AND c.club_type='main' AND r.category IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT')
    AND r.status IN ('scheduled','active')
  FOR UPDATE OF rte;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'mode','not_applicable'); END IF;
  IF private.registration_v2_enabled(e.race_id) THEN
    -- Enforce the same exact clock boundary even if the helper is invoked directly.
    IF NOT EXISTS (
      SELECT 1 FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
      WHERE rr.race_id=e.race_id AND r.status='scheduled'
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') >= rr.rider_submission_deadline_game_at
        AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < private.registration_v2_stage1_at(e.race_id)
    ) THEN RETURN jsonb_build_object('success',false,'mode','registration_v2_not_due_or_started'); END IF;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('regular-auto-lineup:'||e.club_id::text,0));
  SELECT * INTO prep FROM public.race_preparations WHERE race_id=e.race_id AND club_id=e.club_id FOR UPDATE;
  IF prep.id IS NOT NULL AND (prep.status<>'draft' OR prep.startlist_status<>'draft' OR prep.finance_transaction_id IS NOT NULL) THEN
    RETURN jsonb_build_object('success',true,'mode','already_processed');
  END IF;
  IF e.min_riders IS NULL OR e.min_riders<1 OR e.max_riders<e.min_riders THEN RAISE EXCEPTION 'Invalid race lineup limits'; END IF;
  IF prep.id IS NOT NULL AND prep.participating_club_id<>e.participating_club_id THEN RAISE EXCEPTION 'Draft and accepted squad mismatch'; END IF;
  PERFORM public.race_prep_validate_participating_club_v1(e.club_id,e.participating_club_id);
  -- Eligibility is identical to normal selection, plus all overlapping participant entries.
  WITH blocked AS (
    SELECT resource_id FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) WHERE resource_type='rider'
  ), candidates AS (
    SELECT DISTINCT r.id
    FROM public.club_riders cr JOIN public.riders r ON r.id=cr.rider_id
    WHERE cr.club_id=e.participating_club_id AND lower(coalesce(r.availability_status,'fit')) IN ('fit','available','not_fully_fit')
      AND (r.unavailable_until IS NULL OR r.unavailable_until<e.starts)
      AND public.is_developing_rider_race_eligible_v1(r.id,e.participating_club_id,e.starts)
      AND NOT EXISTS (SELECT 1 FROM public.rider_health_cases h WHERE h.rider_id=r.id AND h.status IN ('active','recovering') AND h.selection_blocked)
      AND NOT EXISTS (SELECT 1 FROM blocked b WHERE b.resource_id=r.id)
      AND NOT EXISTS (SELECT 1 FROM public.race_participant_riders pr JOIN public.races other ON other.id=pr.race_id
        WHERE pr.rider_id=r.id AND pr.race_id<>e.race_id AND other.status NOT IN ('cancelled','canceled')
        AND other.start_date::date<=coalesce(e.ends,e.starts) AND coalesce(other.end_date::date,other.start_date::date)>=e.starts)
  ) SELECT coalesce(array_agg(id),'{}'::uuid[]) INTO eligible FROM candidates;
  IF cardinality(eligible)<e.min_riders THEN RETURN jsonb_build_object('success',false,'mode','insufficient_eligible_riders','eligible_count',cardinality(eligible)); END IF;
  SELECT coalesce(array_agg(rider_id ORDER BY start_number NULLS LAST,rider_id),'{}'::uuid[]) INTO chosen
  FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND rider_id=ANY(eligible);
  retained:=cardinality(chosen);
  IF retained>e.max_riders THEN RAISE EXCEPTION 'Existing eligible draft exceeds maximum'; END IF;
  target_count:=greatest(e.min_riders,retained);
  chosen:=chosen||ARRAY(SELECT id FROM unnest(eligible) AS x(id) WHERE NOT id=ANY(chosen) ORDER BY random() LIMIT (target_count-retained));
  added:=cardinality(chosen)-retained;
  IF prep.id IS NULL THEN
    INSERT INTO public.race_preparations(race_id,club_id,participating_club_id,race_team_entry_id,setup_window_opens_on,rider_submission_deadline_on,metadata)
    VALUES(e.race_id,e.club_id,e.participating_club_id,e.id,e.starts-15,e.deadline,jsonb_build_object('automatic_lineup',true))
    RETURNING * INTO prep;
  END IF;
  DELETE FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND NOT rider_id=ANY(chosen);
  INSERT INTO public.race_preparation_riders(race_preparation_id,rider_id,start_number,race_role,default_equipment_setup_id,availability_snapshot_json,rider_snapshot_json,metadata)
  SELECT prep.id,r.id,NULL,'selected',prep.default_equipment_setup_id,
    jsonb_build_object('availability_status',r.availability_status,'fatigue',r.fatigue,'unavailable_until',r.unavailable_until,'unavailable_reason',r.unavailable_reason),
    to_jsonb(r),jsonb_build_object('automatic_lineup',true,'draft_order',x.ord)
  FROM unnest(chosen) WITH ORDINALITY AS x(id,ord) JOIN public.riders r ON r.id=x.id
  WHERE NOT EXISTS(SELECT 1 FROM public.race_preparation_riders old WHERE old.race_preparation_id=prep.id AND old.rider_id=r.id);
  -- Preserve saved roles and start numbers. New rows get unused sequential numbers.
  WITH missing AS (SELECT id,row_number() OVER(ORDER BY coalesce((metadata->>'draft_order')::int,999),id) rn FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND start_number IS NULL),
  free_numbers AS (SELECT n,row_number() OVER(ORDER BY n) rn FROM generate_series(1,e.max_riders+100) n WHERE NOT EXISTS(SELECT 1 FROM public.race_preparation_riders x WHERE x.race_preparation_id=prep.id AND x.start_number=n))
  UPDATE public.race_preparation_riders r SET start_number=f.n FROM missing m JOIN free_numbers f USING(rn) WHERE r.id=m.id;
  IF NOT EXISTS(SELECT 1 FROM public.race_preparation_riders WHERE race_preparation_id=prep.id AND public.race_role_is_captain_v1(race_role)) THEN
    SELECT id INTO v_leader FROM public.race_preparation_riders WHERE race_preparation_id=prep.id ORDER BY start_number NULLS LAST,id LIMIT 1;
    UPDATE public.race_preparation_riders SET race_role='team_leader' WHERE id=v_leader;
  END IF;
  UPDATE public.race_preparations SET rider_count=cardinality(chosen),metadata=metadata||jsonb_build_object('automatic_lineup',true,'automatic_riders_added',added,'manager_riders_retained',retained) WHERE id=prep.id;
  FOREACH v_asset_table IN ARRAY ARRAY['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] LOOP
    EXECUTE format('UPDATE public.%I c SET status=''available'',current_assignment_type=NULL,current_assignment_id=NULL,current_assignment_label=NULL,assignment_locked=false,assignment_start_game_date=NULL,assignment_end_game_date=NULL,updated_at=now() WHERE c.club_id=$1 AND c.status=''assigned'' AND c.current_assignment_type=''race_preparation'' AND c.assignment_end_game_date<public.get_current_game_date_date() AND EXISTS(SELECT 1 FROM public.race_preparations p JOIN public.races r ON r.id=p.race_id WHERE p.id=c.current_assignment_id AND r.status=''completed'')',v_asset_table) USING e.club_id;
  END LOOP;

  DELETE FROM public.race_preparation_staff s WHERE s.race_preparation_id=prep.id AND (NOT EXISTS(SELECT 1 FROM public.club_staff cs WHERE cs.id=s.staff_id AND cs.club_id=e.club_id AND cs.is_active) OR EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) b WHERE b.resource_type='staff' AND b.resource_id=s.staff_id));

  INSERT INTO public.race_preparation_staff(race_preparation_id,staff_id,role_type,assignment_scope,staff_snapshot_json,effect_snapshot_json,metadata)
  SELECT prep.id,s.id,s.role_type,'race',to_jsonb(s),'{}'::jsonb,jsonb_build_object('automatic_lineup',true)
  FROM (SELECT DISTINCT ON (cs.role_type) cs.* FROM public.club_staff cs
    WHERE cs.club_id=e.club_id AND cs.is_active AND cs.team_scope='all'
      AND cs.role_type IN ('mechanic','team_doctor','physio')
      AND NOT EXISTS(SELECT 1 FROM public.race_preparation_staff x WHERE x.race_preparation_id=prep.id AND x.role_type=cs.role_type)
      AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1(e.club_id,e.race_id,prep.id) b WHERE b.resource_type='staff' AND b.resource_id=cs.id)
    ORDER BY cs.role_type,random()) s;
  FOR v_asset IN SELECT * FROM public.race_preparation_assets WHERE race_preparation_id=prep.id ORDER BY asset_slot_key,id LOOP
    v_asset_table:=CASE v_asset.asset_key WHEN 'team_car' THEN 'club_team_cars' WHEN 'team_bus' THEN 'club_team_buses' WHEN 'equipment_van' THEN 'club_equipment_vans' WHEN 'medical_van' THEN 'club_medical_vans' WHEN 'mobile_workshop' THEN 'club_mobile_workshops' ELSE NULL END;
    IF v_asset_table IS NULL THEN CONTINUE; END IF;
    EXECUTE format('SELECT c.id,to_jsonb(c) FROM public.%I c WHERE c.club_id=$1 AND c.condition_percent>=30 AND ((c.status=''available'' AND NOT coalesce(c.assignment_locked,false)) OR (c.status=''assigned'' AND c.current_assignment_type=''race_preparation'' AND c.current_assignment_id=$2)) AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1($1,$3,$2) b WHERE b.resource_type=''asset'' AND b.resource_id=c.id) AND NOT EXISTS(SELECT 1 FROM public.race_preparation_assets a WHERE a.race_preparation_id=$2 AND a.id<>$4 AND a.asset_id=c.id) ORDER BY (c.id=$5) DESC,random() LIMIT 1 FOR UPDATE OF c',v_asset_table) INTO v_replacement,v_snapshot USING e.club_id,prep.id,e.race_id,v_asset.id,v_asset.asset_id;
    IF v_replacement IS NULL THEN DELETE FROM public.race_preparation_assets WHERE id=v_asset.id;
    ELSIF v_replacement<>v_asset.asset_id THEN UPDATE public.race_preparation_assets SET asset_id=v_replacement,display_name=v_snapshot->>'display_name',asset_snapshot_json=v_snapshot,effect_snapshot_json='{}'::jsonb,updated_at=now() WHERE id=v_asset.id;
    END IF;
  END LOOP;

  FOR v_asset IN SELECT * FROM (VALUES ('team_car','team_car_1','club_team_cars'),('team_bus','team_bus','club_team_buses'),('equipment_van','equipment_van','club_equipment_vans'),('medical_van','medical_van','club_medical_vans'),('mobile_workshop','mobile_workshop','club_mobile_workshops')) AS x(asset_key,slot_key,table_name) LOOP
    IF EXISTS(SELECT 1 FROM public.race_preparation_assets a WHERE a.race_preparation_id=prep.id AND a.asset_key=v_asset.asset_key) THEN CONTINUE; END IF;
    EXECUTE format('SELECT c.id,to_jsonb(c) FROM public.%I c WHERE c.club_id=$1 AND c.condition_percent>=30 AND c.status=''available'' AND NOT coalesce(c.assignment_locked,false) AND NOT EXISTS(SELECT 1 FROM public.get_race_preparation_blocked_resources_v1($1,$3,$2) b WHERE b.resource_type=''asset'' AND b.resource_id=c.id) ORDER BY random() LIMIT 1 FOR UPDATE OF c',v_asset.table_name) INTO v_replacement,v_snapshot USING e.club_id,prep.id,e.race_id;
    IF v_replacement IS NOT NULL THEN
      INSERT INTO public.race_preparation_assets(race_preparation_id,asset_key,asset_slot_key,asset_id,display_name,asset_snapshot_json,metadata) VALUES(prep.id,v_asset.asset_key,v_asset.slot_key,v_replacement,v_snapshot->>'display_name',v_snapshot,jsonb_build_object('automatic_lineup',true));
    END IF;
  END LOOP;

  PERFORM 1 FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND EXISTS(SELECT 1 FROM public.race_preparation_supplies s WHERE s.race_preparation_id=prep.id AND s.supply_key=c.supply_key) ORDER BY c.supply_key FOR UPDATE OF c;
  UPDATE public.race_preparation_supplies s SET quantity_reserved=least(s.quantity_reserved,greatest(0,coalesce((SELECT c.quantity_available FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND c.supply_key=s.supply_key),0))) WHERE s.race_preparation_id=prep.id AND s.quantity_reserved>greatest(0,coalesce((SELECT c.quantity_available FROM public.club_race_supplies c WHERE c.club_id=e.club_id AND c.supply_key=s.supply_key),0));
  -- This helper is invoker-only and executable by the privileged scheduler only.
  -- Reuse the normal quote, finance, stage-plan creation and participant sync.
  PERFORM set_config('app.race_prep_participating_club_id',e.participating_club_id::text,true);
  PERFORM set_config('request.jwt.claim.role','service_role',true);
  FOR v_attempt IN 1..16 LOOP
  BEGIN
    result:=public.submit_race_preparation_v1(e.race_id,e.club_id,'auto-deadline-finalise-'||prep.id::text);
    EXIT;
  EXCEPTION WHEN raise_exception THEN
    IF v_attempt=16 THEN RAISE; END IF;
    IF SQLERRM LIKE 'Could not lock asset %' THEN
      DELETE FROM public.race_preparation_assets WHERE race_preparation_id=prep.id AND asset_key=split_part(split_part(SQLERRM,' ',5),'.',1);
      IF NOT FOUND THEN RAISE; END IF;
    ELSIF SQLERRM LIKE 'Could not reserve supply %' THEN
      UPDATE public.race_preparation_supplies SET quantity_reserved=0 WHERE race_preparation_id=prep.id AND supply_key=split_part(split_part(SQLERRM,' ',5),'.',1) AND quantity_reserved>0;
      IF NOT FOUND THEN RAISE; END IF;
    ELSIF SQLERRM LIKE 'Race supply reservation exceeds available unreserved stock for %' THEN
      UPDATE public.race_stage_plans SET rider_supplies_json='{}'::jsonb WHERE race_preparation_id=prep.id AND status='draft' AND rider_supplies_json IS DISTINCT FROM '{}'::jsonb;
      IF NOT FOUND THEN RAISE; END IF;
    ELSE RAISE;
    END IF;
  END;
  END LOOP;
  IF coalesce((result->>'success')::boolean,false) IS NOT TRUE THEN RAISE EXCEPTION 'Automatic submission unsuccessful'; END IF;
  PERFORM public.sync_submitted_race_preparation_to_participants_v1(prep.id);
  PERFORM set_config('request.jwt.claim.role',coalesce(old_role,''),true);
  PERFORM set_config('app.race_prep_participating_club_id',coalesce(old_squad,''),true);
  RETURN jsonb_build_object('success',true,'mode','automatic_lineup_submitted','added',added,'retained',retained,'rider_count',cardinality(chosen),'race_preparation_id',prep.id);
END;
$function$;
