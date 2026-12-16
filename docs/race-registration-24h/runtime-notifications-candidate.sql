-- DRAFT ONLY: apply after policy and runtime hooks on an isolated database.
BEGIN;
-- Existing artwork is referenced by the client presentation catalog, not copied.
INSERT INTO public.notification_types(code,name,source,icon_name,priority,is_active,preference_group)
VALUES
 ('RACE_REGISTRATION_V2_APPLIED','Race application received','game','calendar',2,true,'raceApplicationResults'),
 ('RACE_REGISTRATION_V2_SHORTLISTED','Race preliminary shortlist','game','clock',2,true,'raceApplicationResults'),
 ('RACE_REGISTRATION_V2_STARTED','Race starts','game','flag',2,true,'racePreparation')
ON CONFLICT(code) DO NOTHING;

-- Persistent event ledger: a deleted inbox item must not be re-created every tick.
CREATE TABLE private.registration_v2_notice_events(
  user_id uuid NOT NULL,event_key text NOT NULL,created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(user_id,event_key)
);
ALTER TABLE private.registration_v2_notice_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.registration_v2_notice_events FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION private.registration_v2_notice_once(p_user_id uuid,p_type_code text,p_title text,p_message text,p_action_url text,p_payload_json jsonb,p_event_key text,p_expires_at timestamptz)
RETURNS text LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE v_id text;
BEGIN
  INSERT INTO private.registration_v2_notice_events(user_id,event_key) VALUES(p_user_id,p_event_key) ON CONFLICT DO NOTHING;
  IF NOT FOUND THEN RETURN NULL; END IF;
  v_id:=public.create_user_game_notification_v1(p_user_id,p_type_code,p_title,p_message,p_action_url,p_payload_json,p_event_key,p_expires_at);
  IF v_id IS NULL THEN RAISE EXCEPTION 'Registration notification type inactive or missing'; END IF;
  RETURN v_id;
END $$;
REVOKE ALL ON FUNCTION private.registration_v2_notice_once(uuid,text,text,text,text,jsonb,text,timestamptz) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION private.registration_v2_notice_entry()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','private','pg_temp' AS $$
DECLARE v jsonb; uid uuid; race_name text; event text; code text;
BEGIN
  IF NEW.is_ai_filler OR lower(NEW.entry_source) IN ('ai','ai_fill','ai_filler') THEN RETURN NEW; END IF;
  SELECT rr.metadata->'registration_v2',r.name INTO v,race_name
  FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id WHERE rr.race_id=NEW.race_id;
  IF coalesce(v->>'version','')<>'2' THEN RETURN NEW; END IF;
  IF TG_OP='INSERT' AND NEW.status IN ('applied','under_review','provisionally_accepted') THEN
    event:='application_received'; code:='RACE_REGISTRATION_V2_APPLIED';
  ELSIF TG_OP='UPDATE' AND NEW.status='under_review' AND NEW.decision_reason LIKE 'Registration v2 shortlist:%'
    AND coalesce(OLD.decision_reason,'') NOT LIKE 'Registration v2 shortlist:%' THEN
    event:='preliminary_retained'; code:='RACE_REGISTRATION_V2_SHORTLISTED';
  ELSE RETURN NEW; END IF;
  uid:=public.get_club_owner_user_id_v1(NEW.club_id);
  IF uid IS NULL THEN RETURN NEW; END IF;
  PERFORM private.registration_v2_notice_once(uid,code,
    CASE event WHEN 'application_received' THEN 'Application received: ' ELSE 'Preliminary selection: ' END||race_name,
    CASE event WHEN 'application_received' THEN 'Your application has been received.' ELSE 'Your team remains in contention. Final selection is still pending.' END,
    '/dashboard/races/'||NEW.race_id::text,
    v||jsonb_build_object('registration_event_v2',event,'race_id',NEW.race_id,'race_name',race_name,'race_team_entry_id',NEW.id,'club_id',NEW.club_id),
    'registration-v2-'||event||'-'||NEW.id::text,NULL);
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- A notification failure must not reject a valid race application.
  RAISE WARNING 'Registration notification failure for %: %',NEW.id,SQLERRM;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_registration_v2_notice_entry AFTER INSERT OR UPDATE OF status,decision_reason ON public.race_team_entries
FOR EACH ROW EXECUTE FUNCTION private.registration_v2_notice_entry();

-- Enrich existing final-decision and lineup notices in place, avoiding duplicates.
CREATE OR REPLACE FUNCTION private.registration_v2_enrich_notification()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE code text; v jsonb; e record; rid uuid; event text;
BEGIN
  SELECT nt.code INTO code FROM public.notification_types nt WHERE nt.id=NEW.type_id;
  IF code NOT IN ('RACE_APPLICATION_ACCEPTED','RACE_APPLICATION_DECLINED','RACE_PLAN_FINALISED','RACE_PLAN_DEADLINE_REMINDER') THEN RETURN NEW; END IF;
  IF NEW.payload_json->>'race_id' IS NULL OR NEW.payload_json->>'race_id' !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RETURN NEW; END IF;
  rid:=(NEW.payload_json->>'race_id')::uuid;
  SELECT rr.metadata->'registration_v2' INTO v FROM public.race_entry_rules rr WHERE rr.race_id=rid;
  IF coalesce(v->>'version','')<>'2' THEN RETURN NEW; END IF;
  IF code='RACE_APPLICATION_ACCEPTED' THEN
    event:='final_accepted';
    NEW.action_url:='/dashboard/race-preparation?tab=acceptedRaces&raceId='||rid::text;
    NEW.message:='Your team was accepted. Race Preparation is open until '||(v->>'rider_lock_game_at')||' game time.';
  ELSIF code='RACE_APPLICATION_DECLINED' THEN
    SELECT decision_reason INTO e FROM public.race_team_entries WHERE id::text=NEW.payload_json->>'race_team_entry_id';
    event:=CASE WHEN e.decision_reason LIKE 'Registration v2 preliminary rejection:%' THEN 'preliminary_rejected' ELSE 'final_rejected' END;
    IF event='preliminary_rejected' THEN NEW.title:='Preliminary selection: rejected'; NEW.message:='Your team was not shortlisted. You can apply for another race.'; END IF;
  ELSIF code='RACE_PLAN_FINALISED' AND (NEW.payload_json->>'event_type'='race_plan_auto_submitted' OR
       (NEW.payload_json->>'event_type'='automatic_lineup_submitted' AND NEW.payload_json->>'added'='0')) THEN
    event:='plan_locked';
  ELSIF code='RACE_PLAN_DEADLINE_REMINDER' AND NEW.payload_json->>'event_type' IS DISTINCT FROM 'automatic_lineup_reminder' THEN
    event:='lock_reminder';
  ELSE RETURN NEW; END IF;
  NEW.payload_json:=coalesce(NEW.payload_json,'{}'::jsonb)||v||jsonb_build_object('registration_event_v2',event);
  RETURN NEW;
END $$;
CREATE TRIGGER zzzz_registration_v2_enrich_notification BEFORE INSERT ON public.notifications
FOR EACH ROW EXECUTE FUNCTION private.registration_v2_enrich_notification();

-- Use the existing 24-hour auto-lineup reminder and fallback copy.
-- Add a 72-hour reminder and actual-race-start notice with per-entry deduplication.
CREATE OR REPLACE FUNCTION private.registration_v2_due_notices()
RETURNS integer LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rec record; v_now timestamp:=(public.get_current_game_timestamp() AT TIME ZONE 'UTC'); n integer:=0; v_event text; v_code text; v_title text;
BEGIN
  FOR rec IN SELECT e.id,e.club_id,e.race_id,r.name,r.status,rr.metadata->'registration_v2' AS timeline,
    public.get_club_owner_user_id_v1(e.club_id) AS uid
    FROM public.race_team_entries e JOIN public.races r ON r.id=e.race_id
    JOIN public.race_entry_rules rr ON rr.race_id=r.id
    WHERE e.status='accepted' AND NOT e.is_ai_filler AND e.entry_source='user'
      AND rr.metadata #>> '{registration_v2,version}'='2'
      AND ((r.status='scheduled' AND (rr.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp>v_now+interval '24 hours'
        AND (rr.metadata #>> '{registration_v2,rider_lock_game_at}')::timestamp<=v_now+interval '72 hours')
      OR (r.status='active' AND (rr.metadata #>> '{registration_v2,stage1_start_game_at}')::timestamp<=v_now))
  LOOP
    IF rec.uid IS NULL THEN CONTINUE; END IF;
    IF rec.status='active' THEN v_event:='race_start'; v_code:='RACE_REGISTRATION_V2_STARTED'; v_title:='Race starts: ';
    ELSE v_event:='lock_reminder'; v_code:='RACE_PLAN_DEADLINE_REMINDER'; v_title:='Race preparation deadline: '; END IF;
    PERFORM private.registration_v2_notice_once(rec.uid,v_code,v_title||rec.name,
      CASE WHEN rec.status='active' THEN 'Your race has started.' ELSE 'Your saved Race Plan will be locked at '||(rec.timeline->>'rider_lock_game_at')||' game time.' END,
      CASE WHEN rec.status='active' THEN '/dashboard/races/'||rec.race_id::text ELSE '/dashboard/race-preparation?tab=acceptedRaces&raceId='||rec.race_id::text END,
      rec.timeline||jsonb_build_object('registration_event_v2',v_event,'race_id',rec.race_id,'race_name',rec.name,'race_team_entry_id',rec.id,'club_id',rec.club_id),
      'registration-v2-'||v_event||'-'||rec.id::text,NULL);
    n:=n+1;
  END LOOP;
  RETURN n;
END $$;
REVOKE ALL ON FUNCTION private.registration_v2_notice_entry(),private.registration_v2_enrich_notification(),private.registration_v2_due_notices() FROM PUBLIC,anon,authenticated;
-- Internal scheduler helper; preserve the private-schema boundary.
REVOKE ALL ON FUNCTION private.registration_v2_due_notices() FROM service_role;
-- Deliver the race-start event when status changes, not just during a daily pass.
CREATE OR REPLACE FUNCTION private.registration_v2_notice_race_start()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','private','pg_temp' AS $$
DECLARE v jsonb; rec record;
BEGIN
  IF NEW.status<>'active' OR OLD.status='active' THEN RETURN NEW; END IF;
  SELECT metadata->'registration_v2' INTO v FROM public.race_entry_rules WHERE race_id=NEW.id;
  IF coalesce(v->>'version','')<>'2' THEN RETURN NEW; END IF;
  IF (public.get_current_game_timestamp() AT TIME ZONE 'UTC') < (v->>'stage1_start_game_at')::timestamp THEN RETURN NEW; END IF;
  FOR rec IN SELECT e.id,e.club_id,public.get_club_owner_user_id_v1(e.club_id) uid FROM public.race_team_entries e
    WHERE e.race_id=NEW.id AND e.status='accepted' AND e.entry_source='user' AND NOT e.is_ai_filler
  LOOP
    IF rec.uid IS NULL THEN CONTINUE; END IF;
    BEGIN
      PERFORM private.registration_v2_notice_once(rec.uid,'RACE_REGISTRATION_V2_STARTED','Race starts: '||NEW.name,'Your race has started.',
        '/dashboard/races/'||NEW.id::text,v||jsonb_build_object('registration_event_v2','race_start','race_id',NEW.id,'race_name',NEW.name,'race_team_entry_id',rec.id,'club_id',rec.club_id),
        'registration-v2-race_start-'||rec.id::text,NULL);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Race-start notification failed for %: %',rec.id,SQLERRM;
    END;
  END LOOP;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_registration_v2_notice_race_start AFTER UPDATE OF status ON public.races
FOR EACH ROW EXECUTE FUNCTION private.registration_v2_notice_race_start();
REVOKE ALL ON FUNCTION private.registration_v2_notice_race_start() FROM PUBLIC,anon,authenticated;
COMMIT;
-- Release gate: wire due_notices to the existing privileged notification scheduler,
-- verify daily application-open digest on updated dates, and test actual event delivery.
