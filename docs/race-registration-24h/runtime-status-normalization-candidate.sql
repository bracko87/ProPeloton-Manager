-- Disposable review candidate; not an approved production migration.
-- Run after routing and resubmission patches, in the same transaction.
DO $normalize$
DECLARE expected bigint; changed bigint; now_game timestamp;
BEGIN
  now_game := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
  IF now_game IS NULL THEN RAISE EXCEPTION 'Missing game clock'; END IF;
  -- Serialize against application submission, cancellation and review.
  PERFORM rr.race_id FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
  WHERE rr.metadata#>>'{registration_v2,version}'='2' AND r.status='scheduled'
    AND r.start_date::date>=now_game::date ORDER BY rr.race_id FOR UPDATE OF rr;
  CREATE TEMP TABLE registration_status_before ON COMMIT DROP AS
  SELECT e.id,e.race_id,to_jsonb(e)-'status' AS preserved
  FROM public.race_team_entries e JOIN public.race_entry_rules rr ON rr.race_id=e.race_id
  JOIN public.races r ON r.id=e.race_id
  WHERE rr.metadata#>>'{registration_v2,version}'='2' AND r.status='scheduled'
    AND r.start_date::date>=now_game::date AND e.status='applied';
  SELECT count(*) INTO expected FROM registration_status_before;
  IF EXISTS(SELECT 1 FROM registration_status_before b JOIN public.races r ON r.id=b.race_id
    JOIN public.race_entry_rules rr ON rr.race_id=r.id
    WHERE lower(coalesce(r.metadata->>'race_startlist_captains_finalized','false')) IN ('true','1','yes')
      OR rr.applications_status NOT IN ('open','not_open','scheduled')
      OR coalesce(rr.metadata#>>'{registration_v2,application_close_game_at}','')=''
      OR now_game >= (rr.metadata#>>'{registration_v2,application_close_game_at}')::timestamp
      OR NOT public.club_race_application_allowed_v1(r.id)
      OR EXISTS(SELECT 1 FROM public.race_stages s JOIN public.race_stage_authoritative_runs a ON a.stage_id=s.id WHERE s.race_id=r.id)
      OR EXISTS(SELECT 1 FROM public.race_stages s JOIN public.race_stage_results x ON x.stage_id=s.id WHERE s.race_id=r.id)
      OR EXISTS(SELECT 1 FROM public.race_stages s JOIN public.race_stage_simulation_runs x ON x.stage_id=s.id WHERE s.race_id=r.id AND x.status IN ('running','completed'))
  ) THEN RAISE EXCEPTION 'Unsafe pending entry found; investigate before normalization'; END IF;
  UPDATE public.race_team_entries e SET status='under_review'
  FROM registration_status_before b WHERE e.id=b.id AND e.status='applied';
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed<>expected THEN RAISE EXCEPTION 'Expected %, changed %',expected,changed; END IF;
  IF EXISTS(SELECT 1 FROM registration_status_before b LEFT JOIN public.race_team_entries e ON e.id=b.id
    WHERE e.id IS NULL OR e.status<>'under_review' OR (to_jsonb(e)-'status') IS DISTINCT FROM b.preserved)
  THEN RAISE EXCEPTION 'Unexpected application field change'; END IF;
  RAISE NOTICE 'Normalized % pending entries; all other entry fields preserved',changed;
END
$normalize$;
