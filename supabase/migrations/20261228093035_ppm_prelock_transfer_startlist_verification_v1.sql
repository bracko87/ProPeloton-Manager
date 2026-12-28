-- Production migration 20261228093035 applied after rollback-only live-schema rehearsal on Tour de Langkawi and Muscat Road Classic.
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='55s';
-- REVIEW CANDIDATE. Run only on a disposable DB until the complete integration suite passes.
-- Reconcile an established regular startlist before its composition lock, with a
-- second invocation at engine handoff. No historical or already-calculated mutation.
CREATE OR REPLACE FUNCTION private.ppm_transfer_startlist_conflicts_v1(p_race_id uuid)
RETURNS TABLE(entry_id uuid, club_id uuid, squad_id uuid, min_riders integer,
              registered_count integer, sold_riders uuid[], remaining_count integer, lock_at timestamp)
LANGUAGE sql STABLE SET search_path TO pg_catalog, public, private AS $fn$
 WITH eligible AS (
  SELECT e.id entry_id,e.club_id,coalesce(e.participating_club_id,e.club_id) squad_id,
    rr.min_riders_per_team min_riders,
    private.ppm_team_composition_deadline_v1(e.race_id,e.club_id,rr.rider_submission_deadline_game_at) lock_at
  FROM public.race_team_entries e JOIN public.races r ON r.id=e.race_id
  JOIN public.race_entry_rules rr ON rr.race_id=r.id
  WHERE r.id=p_race_id AND r.status='scheduled'
    AND r.category IN ('1.2','2.2','1.1','2.1','1.HC','2.HC','1.Pro','2.Pro','1.UWT','2.UWT')
    AND private.registration_v2_enabled(r.id)
    AND (public.get_current_game_timestamp() AT TIME ZONE 'UTC')<private.registration_v2_stage1_at(r.id)
    AND e.status IN ('accepted','confirmed') AND e.missed_startlist_at IS NULL
    AND NOT EXISTS(SELECT 1 FROM public.race_stage_simulation_runs sr JOIN public.race_stages rs ON rs.id=sr.stage_id WHERE rs.race_id=r.id)
 ), roster AS (
  SELECT e.*,pr.rider_id,
   NOT EXISTS(SELECT 1 FROM public.club_riders cr WHERE cr.club_id=e.squad_id AND cr.rider_id=pr.rider_id)
   AND (NOT EXISTS(SELECT 1 FROM public.club_riders cr_any WHERE cr_any.rider_id=pr.rider_id)
   OR (EXISTS(SELECT 1 FROM public.rider_transfer_events te WHERE te.rider_id=pr.rider_id
      AND te.event_type='transfer_completed' AND te.seller_club_id IN (e.club_id,e.squad_id)
      AND te.buyer_club_id<>e.club_id)
   AND EXISTS(SELECT 1 FROM public.club_riders cr JOIN public.clubs actual ON actual.id=cr.club_id
       WHERE cr.rider_id=pr.rider_id AND cr.club_id NOT IN (e.squad_id,e.club_id)
         AND coalesce(actual.parent_club_id,actual.id)<>e.club_id)))
   AS sold
  FROM eligible e JOIN public.race_participant_riders pr ON pr.race_id=p_race_id AND pr.team_id=e.squad_id
 )
 SELECT entry_id,club_id,squad_id,min_riders,count(*)::integer,
   array_agg(rider_id ORDER BY rider_id) FILTER(WHERE sold),
   count(*) FILTER(WHERE NOT sold)::integer,lock_at
 FROM roster GROUP BY entry_id,club_id,squad_id,min_riders,lock_at
 HAVING bool_or(sold)
$fn$;
REVOKE ALL ON FUNCTION private.ppm_transfer_startlist_conflicts_v1(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.ppm_transfer_startlist_conflicts_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION private.ppm_reconcile_transfer_startlist_v1(p_race_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO pg_catalog,public,private,pg_temp AS $fn$
DECLARE x record; p record; v_now timestamp; v_count integer; v_out jsonb:='[]'; t text; v_owner uuid;
BEGIN
  -- Same transaction lock as the authoritative deadline processor.
  PERFORM pg_advisory_xact_lock(hashtextextended('automatic-race-lineup-deadline-processor',0));
  PERFORM 1 FROM public.races WHERE id=p_race_id AND status='scheduled' FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','not_scheduled'); END IF;
  v_now:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
  IF v_now>=private.registration_v2_stage1_at(p_race_id) OR EXISTS(
   SELECT 1 FROM public.race_stage_simulation_runs sr JOIN public.race_stages rs ON rs.id=sr.stage_id WHERE rs.race_id=p_race_id)
  THEN RETURN jsonb_build_object('status','already_started_or_calculated'); END IF;

  FOR x IN SELECT * FROM private.ppm_transfer_startlist_conflicts_v1(p_race_id) ORDER BY entry_id LOOP
    IF x.lock_at IS NULL OR v_now<x.lock_at-interval '5 minutes' THEN CONTINUE; END IF;
    -- The five-minute check is an advisory preflight. The final decision at
    -- the exact lock is atomic and never prematurely marks a team as missed.
    IF v_now<x.lock_at THEN
      v_out:=v_out||jsonb_build_array(to_jsonb(x)||jsonb_build_object('mode','prelock_preview'));
      CONTINUE;
    END IF;
    PERFORM 1 FROM public.race_team_entries WHERE id=x.entry_id AND status IN ('accepted','confirmed') AND missed_startlist_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN CONTINUE; END IF;
    -- Re-read the conflict under entry lock. If the rider returned, no change.
    SELECT * INTO x FROM private.ppm_transfer_startlist_conflicts_v1(p_race_id) c WHERE c.entry_id=x.entry_id;
    IF NOT FOUND THEN CONTINUE; END IF;
    IF EXISTS(SELECT 1 FROM public.race_stage_plans sp JOIN public.race_preparations rp ON rp.id=sp.race_preparation_id
              WHERE rp.race_id=p_race_id AND rp.club_id=x.club_id AND coalesce(sp.engine_stage_payload_json,'{}')<>'{}'::jsonb)
    THEN RETURN jsonb_build_object('status','locked_payload_requires_review','entry_id',x.entry_id); END IF;

    -- Remove sold riders from the canonical preparation too, otherwise a later
    -- participant sync would resurrect them. Preserve every other rider/tactic.
    FOR p IN SELECT id FROM public.race_preparations WHERE race_id=p_race_id AND club_id=x.club_id FOR UPDATE LOOP
      DELETE FROM public.race_preparation_riders WHERE race_preparation_id=p.id AND rider_id=ANY(x.sold_riders);
      UPDATE public.race_stage_plans SET
        rider_equipment_json=private.registration_v2_keep_rider_keys(rider_equipment_json,p.id),
        rider_roles_json=private.registration_v2_keep_rider_keys(rider_roles_json,p.id),
        rider_individual_tactics_json=private.registration_v2_keep_rider_keys(rider_individual_tactics_json,p.id),
        rider_supplies_json=private.registration_v2_keep_rider_keys(rider_supplies_json,p.id),
        updated_at=now() WHERE race_preparation_id=p.id;
      UPDATE public.race_preparations SET rider_count=(SELECT count(*) FROM public.race_preparation_riders WHERE race_preparation_id=p.id),
        metadata=coalesce(metadata,'{}')||jsonb_build_object('prelock_transfer_removed_riders',x.sold_riders),updated_at=now()
      WHERE id=p.id;
    END LOOP;
    DELETE FROM public.race_participant_riders WHERE race_id=p_race_id AND team_id=x.squad_id AND rider_id=ANY(x.sold_riders);
    SELECT count(*) INTO v_count FROM public.race_participant_riders WHERE race_id=p_race_id AND team_id=x.squad_id;
    IF v_count>=x.min_riders THEN
      PERFORM public.race_assign_team_captains_v1(p_race_id,x.squad_id,true);
      v_out:=v_out||jsonb_build_array(to_jsonb(x)||jsonb_build_object('mode','retained','remaining_count',v_count));
    ELSE
      -- Sporting missed-startlist status, not a deliberate withdrawal.
      -- No additional finance/commitment penalty: pending a separate explicit
      -- policy decision. Already-booked normal preparation costs stay intact.
      UPDATE public.race_team_entries SET status='missed_startlist',
        missed_startlist_at=coalesce(missed_startlist_at,now()),
        decision_reason='Rider no longer belongs to the team at final startlist verification; below required rider count.',updated_at=now()
        WHERE id=x.entry_id;
      FOR p IN SELECT id FROM public.race_preparations WHERE race_id=p_race_id AND club_id=x.club_id FOR UPDATE LOOP
        UPDATE public.race_preparations SET status='missed_startlist',startlist_status='missed_startlist',
          locked_at=coalesce(locked_at,now()),metadata=coalesce(metadata,'{}')||jsonb_build_object('prelock_transfer_missed_startlist',true),updated_at=now() WHERE id=p.id;
        FOREACH t IN ARRAY ARRAY['club_team_cars','club_team_buses','club_equipment_vans','club_medical_vans','club_mobile_workshops'] LOOP
          EXECUTE format('UPDATE public.%I SET status=''available'',current_assignment_type=NULL,current_assignment_id=NULL,current_assignment_label=NULL,assignment_locked=false,assignment_start_game_date=NULL,assignment_end_game_date=NULL,updated_at=now() WHERE current_assignment_type=''race_preparation'' AND current_assignment_id=$1 AND club_id=$2',t) USING p.id,x.club_id;
        END LOOP;
      END LOOP;
      DELETE FROM public.race_participant_riders WHERE race_id=p_race_id AND team_id=x.squad_id;
      DELETE FROM public.race_participant_teams WHERE race_id=p_race_id AND team_id=x.squad_id;
      v_out:=v_out||jsonb_build_array(to_jsonb(x)||jsonb_build_object('mode','missed_startlist','remaining_count',v_count));
      SELECT owner_user_id INTO v_owner FROM public.clubs WHERE id=x.club_id;
      IF v_owner IS NOT NULL THEN
        PERFORM public.create_user_game_notification_v1(v_owner,'RACE_PLAN_NEEDS_ATTENTION','Race startlist missed after ownership verification',
          format('The final verification found %s remaining registered riders; %s were required.',v_count,x.min_riders),
          '/dashboard/race-preparation?tab=acceptedRaces',
          jsonb_build_object('event_type','transfer_startlist_missed','race_id',p_race_id,'remaining',v_count,'minimum',x.min_riders),
          'transfer-startlist-missed-'||x.entry_id,NULL);
      END IF;
    END IF;
  END LOOP;
  RETURN jsonb_build_object('status','checked','outcomes',v_out);
END;
$fn$;
REVOKE ALL ON FUNCTION private.ppm_reconcile_transfer_startlist_v1(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.ppm_reconcile_transfer_startlist_v1(uuid) TO service_role;

CREATE OR REPLACE FUNCTION private.ppm_process_prelock_transfer_checks_v1()
RETURNS jsonb LANGUAGE plpgsql SET search_path TO pg_catalog,public,private,pg_temp AS $fn$
DECLARE x record; result jsonb:='[]'; v_now timestamp:=public.get_current_game_timestamp() AT TIME ZONE 'UTC';
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('automatic-race-lineup-deadline-processor',0)) THEN RETURN jsonb_build_object('status','already_running'); END IF;
 FOR x IN SELECT DISTINCT r.id FROM public.races r JOIN public.race_entry_rules rr ON rr.race_id=r.id
  WHERE r.status='scheduled' AND r.start_date>=v_now::date
  AND private.registration_v2_enabled(r.id)
  AND EXISTS(SELECT 1 FROM public.race_participant_riders pr WHERE pr.race_id=r.id AND NOT EXISTS(SELECT 1 FROM public.club_riders cr WHERE cr.club_id=pr.team_id AND cr.rider_id=pr.rider_id))
  AND EXISTS(SELECT 1 FROM private.ppm_transfer_startlist_conflicts_v1(r.id) c WHERE c.lock_at<=v_now+interval '5 minutes')
 LOOP
   BEGIN
     result:=result||jsonb_build_array(private.ppm_reconcile_transfer_startlist_v1(x.id));
   EXCEPTION WHEN OTHERS THEN
     RAISE WARNING 'Prelock transfer check failed for race %: %',x.id,SQLERRM;
     result:=result||jsonb_build_array(jsonb_build_object('status','error','race_id',x.id,'error',SQLERRM));
   END;
 END LOOP;
 RETURN jsonb_build_object('status','checked','results',result);
END;
$fn$;
REVOKE ALL ON FUNCTION private.ppm_process_prelock_transfer_checks_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.ppm_process_prelock_transfer_checks_v1() TO service_role;

-- Source patches below deliberately stop on unexpected source shape. No
-- replacement of the rest of the production function, ACL, or lock policy.
DO $guard$
DECLARE d text; needle text; replacement text;
BEGIN
 SELECT pg_get_functiondef('public.process_due_race_startlist_deadlines_v1()'::regprocedure) INTO d;
 needle:='  -- Dedicated once-per-entry reminder in the 24 game hours before the deadline.';
 replacement:='  PERFORM private.ppm_process_prelock_transfer_checks_v1();'||chr(10)||needle;
 IF strpos(d,'PERFORM private.ppm_process_prelock_transfer_checks_v1();')=0 THEN
   IF strpos(d,needle)=0 THEN RAISE EXCEPTION 'Unexpected deadline processor source'; END IF;
   EXECUTE replace(d,needle,replacement);
 END IF;
 SELECT pg_get_functiondef('private.complete_regular_race_lineup_v1(uuid)'::regprocedure) INTO d;
 needle:='AND NOT EXISTS (SELECT 1 FROM blocked b WHERE b.resource_id=r.id)';
 replacement:=needle||chr(10)||'      AND NOT EXISTS (SELECT 1 FROM public.race_participant_riders pr_same WHERE pr_same.race_id=e.race_id AND pr_same.rider_id=r.id AND pr_same.team_id<>e.participating_club_id)';
 IF strpos(d,'pr_same.race_id=e.race_id')=0 THEN
   IF strpos(d,needle)=0 THEN RAISE EXCEPTION 'Unexpected automatic lineup source'; END IF;
   EXECUTE replace(d,needle,replacement);
 END IF;
 SELECT pg_get_functiondef('public.race_startlist_engine_readiness_v1(uuid)'::regprocedure) INTO d;
 needle:='and v_pending_human_preparations = 0';
 replacement:=needle||chr(10)||'    and not exists (select 1 from private.ppm_transfer_startlist_conflicts_v1(p_race_id) c where c.lock_at<=v_current_game_at)';
 IF strpos(d,'private.ppm_transfer_startlist_conflicts_v1(p_race_id)')=0 THEN
   IF strpos(d,needle)=0 OR strpos(d,'when v_pending_human_preparations > 0')=0 THEN RAISE EXCEPTION 'Unexpected readiness source'; END IF;
   d:=replace(d,needle,replacement);
   d:=replace(d,'when v_pending_human_preparations > 0','when exists (select 1 from private.ppm_transfer_startlist_conflicts_v1(p_race_id) c where c.lock_at<=v_current_game_at) then ''prelock_transfer_reconciliation_pending'''||chr(10)||'    when v_pending_human_preparations > 0');
   EXECUTE d;
 END IF;
END;
$guard$;
-- REVIEW ONLY: separate installation after disposable integration checks and production approval.
-- Existing deadline processor also performs the final check. This minute cadence
-- gives each transfer conflict a preflight in the five game minutes before lock.
-- The same advisory lock prevents overlaps with the existing deadline worker.

SELECT cron.schedule('ppm-prelock-transfer-startlist-v1','* * * * *',
  'select private.ppm_process_prelock_transfer_checks_v1();');

