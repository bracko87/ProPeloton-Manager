\set ON_ERROR_STOP on
-- Review-only consolidated cutover. Execute atomically only after release approval.
BEGIN;
DO $$ BEGIN IF current_database() NOT LIKE '%test%' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Disposable local test database required'; END IF; END $$;


CREATE OR REPLACE FUNCTION private.registration_v2_legacy_application_adapter(p_race_id uuid,p_club_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO public,pg_temp AS $fn$
DECLARE c uuid; result jsonb; e record;
BEGIN
  c := coalesce(p_club_id,public.get_my_primary_club_id());
  IF auth.uid() IS NULL THEN RETURN jsonb_build_object('success',false,'error','auth_required'); END IF;
  IF c IS NULL THEN RETURN jsonb_build_object('success',false,'error','club_not_found'); END IF;
  IF public.saturn_test_account_requires_guard_v1() AND NOT public.saturn_test_account_can_mutate_v1(c) THEN
    RETURN jsonb_build_object('success',false,'error','test_account_ineligible_or_expired');
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.clubs WHERE id=c AND owner_user_id=auth.uid() AND deleted_at IS NULL AND is_active IS TRUE AND is_ai IS FALSE) THEN
    RETURN jsonb_build_object('success',false,'error','club_access_denied');
  END IF;
  result := public.submit_race_application_v1(p_race_id,c);
  IF result->>'error'='application_already_exists' THEN
    SELECT id,status INTO e FROM public.race_team_entries WHERE race_id=p_race_id AND club_id=c;
    IF FOUND AND e.status IN ('applied','under_review','provisionally_accepted','accepted') THEN
      RETURN jsonb_build_object('success',true,'already_exists',true,'race_id',p_race_id,'club_id',c,'entry_id',e.id,'entry_status',CASE WHEN e.status IN ('applied','provisionally_accepted') THEN 'under_review' ELSE e.status END,'message','Application already submitted.');
    END IF;
  END IF;
  RETURN result || jsonb_build_object('entry_id',result->'race_team_entry_id','entry_status',result->'status');
END
$fn$;
REVOKE ALL ON FUNCTION private.registration_v2_legacy_application_adapter(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;




DO $patch$
DECLARE d text; f regprocedure; a text; expected text; item record;
BEGIN
  FOR item IN SELECT * FROM (VALUES
    ('public.apply_for_race_v1(uuid,uuid)','c88336909318ad73afe7215c00e87780'),
    ('public.submit_race_application_v1(uuid,uuid)','ede817f1fb0c4762e4f6d9fee2553aec'),
    ('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)','99ebe1ef769242093f191a131d852343'),
    ('private.ppm_eight_auto_pursue_each_target_v1(boolean)','92b5f6e06d6cd398cd7706be75997d3d'),
    ('private.ppm_process_six_auto_teams_v1(boolean,boolean)','b71ad9d5aa47f58ab7443e8fe4366e6b'),
    ('private.ppm_six_auto_pursue_one_target_v1(boolean)','7867b05f3ff22057806fd8dca735630a')
  ) AS t(signature,fingerprint)
  LOOP
    IF md5(pg_get_functiondef(item.signature::regprocedure)) IS DISTINCT FROM item.fingerprint THEN
      RAISE EXCEPTION 'Unexpected baseline: %',item.signature;
    END IF;
  END LOOP;
  f := 'public.apply_for_race_v1(uuid,uuid)'::regprocedure;
  d := pg_get_functiondef(f);
  a := '  v_user_id := auth.uid();';
  IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing routing anchor'; END IF;
  d := replace(d,a,$route$  IF private.registration_v2_enabled(p_race_id) THEN
    RETURN private.registration_v2_legacy_application_adapter(p_race_id,p_club_id);
  END IF;
  v_user_id := auth.uid();$route$);
  EXECUTE d;
  FOR item IN SELECT * FROM (VALUES
    ('private.ppm_eight_auto_pursue_each_target_v1(boolean)','v_application'),
    ('private.ppm_process_six_auto_teams_v1(boolean,boolean)','application'),
    ('private.ppm_six_auto_pursue_one_target_v1(boolean)','v_application')
  ) AS t(signature,var)
  LOOP
    d := pg_get_functiondef(item.signature::regprocedure);
    a := item.var || '->>''entry_status''=''applied''';
    IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing automation anchor: %',item.signature; END IF;
    EXECUTE replace(d,a,'(' || item.var || '->>''entry_status'') IN (''applied'',''under_review'')');
  END LOOP;
END
$patch$;

-- Apply AFTER compatibility candidate, which fingerprints the original core.
DO $patch$
DECLARE d text; a text;
BEGIN
  d := pg_get_functiondef('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)'::regprocedure);
  IF md5(d) IS DISTINCT FROM '99ebe1ef769242093f191a131d852343' THEN RAISE EXCEPTION 'Unexpected application core baseline'; END IF;
  a := '  if found then' || chr(10) || '    return jsonb_build_object(''success'',false,''error'',''application_already_exists'',''status'',v_existing.status);';
  IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing existing entry anchor'; END IF;
  d := replace(d,a,$body$  if found then
    if private.registration_v2_enabled(p_race_id) and v_existing.status in ('withdrawn','cancelled') then
      if exists(select 1 from public.race_preparations rp where rp.race_id=p_race_id and rp.club_id=v_club_id and (rp.finance_transaction_id is not null or rp.status in ('submitted','locked','sent_to_engine'))) then
        return jsonb_build_object('success',false,'error','race_locked');
      end if;
      v_score := public.get_or_create_club_race_commitment_score_v1(v_club_id);
      update public.race_team_entries set status='under_review',commitment_score_snapshot=v_score,
        acceptance_score=null,review_round=null,decision_reason='Application resubmitted by user',
        reviewed_at=null,final_decision_at=null,withdrawn_at=null,missed_startlist_at=null,updated_at=now()
      where id=v_existing.id and status in ('withdrawn','cancelled') returning id into v_entry_id;
      if not found then return jsonb_build_object('success',false,'error','application_state_changed'); end if;
      return jsonb_build_object('success',true,'race_id',p_race_id,'club_id',v_club_id,'race_team_entry_id',v_entry_id,'status','under_review','race_commitment_score',v_score,'message','Race application resubmitted.');
    end if;
    return jsonb_build_object('success',false,'error','application_already_exists','status',v_existing.status);$body$);
  EXECUTE d;
END
$patch$;

-- Guard V2 against stale open registration metadata on non-scheduled races.
DO $guard$
DECLARE d text; a text;
BEGIN
 d := pg_get_functiondef('public.submit_race_application_pre_uwt_policy_v1(uuid,uuid)'::regprocedure);
 a := '  if not found then return jsonb_build_object(''success'',false,''error'',''race_not_found''); end if;';
 IF strpos(d,a)=0 THEN RAISE EXCEPTION 'Missing race guard anchor'; END IF;
 EXECUTE replace(d,a,a || chr(10) || '  if private.registration_v2_enabled(p_race_id) and v_race.status is distinct from ''scheduled'' then return jsonb_build_object(''success'',false,''error'',''applications_closed''); end if;');
END
$guard$;


-- Disposable review candidate; not an approved production migration.
-- Run after routing and resubmission patches, in the same transaction.
-- Synthetic migration fixture; transaction is rolled back.
INSERT INTO public.countries(code,name) VALUES ('DE','Germany') ON CONFLICT DO NOTHING;
INSERT INTO public.race_category_rules(race_class_code,display_name,race_format,target_teams,min_teams,max_teams,min_riders_per_team,max_riders_per_team,prize_fund_min_cash,prize_fund_max_cash) VALUES ('1.1','Test classic','one_day',20,10,22,5,7,0,0) ON CONFLICT DO NOTHING;
INSERT INTO public.races(id,name,start_date,end_date,country_code,category,planned_start_hour_number) VALUES ('90000000-0000-4000-8000-000000000001','Registration test classic','2000-03-05','2000-03-05','DE','1.1',12);
INSERT INTO public.race_entry_rules(race_id,race_class_code,target_teams,min_teams,max_teams,min_riders_per_team,max_riders_per_team,applications_status,prize_fund_cash,applications_open_game_date,applications_close_game_date,metadata) VALUES ('90000000-0000-4000-8000-000000000001','1.1',20,10,22,5,7,'open',0,'2000-02-04','2000-02-20','{"registration_v2":{"version":"2","application_open_game_at":"2000-02-04 12:00:00","application_close_game_at":"2000-02-20 12:00:00","preliminary_game_at":"2000-02-13 12:00:00","rider_lock_game_at":"2000-03-04 12:00:00"}}');
-- Disable only club initialization triggers for synthetic fixture creation.
-- All registration triggers and constraints remain enabled.
ALTER TABLE public.clubs DISABLE TRIGGER USER;
INSERT INTO public.clubs(id,name,country_code,primary_color,secondary_color,club_tier,world_tier,is_ai,is_active,logo_path) VALUES ('90000000-0000-4000-8000-000000000011','Registration Fixture Cycling','DE','#112233','#445566','worldteam',1,true,true,'fixtures/registration-test-cycling.png');
ALTER TABLE public.clubs ENABLE TRIGGER USER;

INSERT INTO public.race_team_entries(race_id,club_id,participating_club_id,status,commitment_score_snapshot) VALUES ('90000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000011','90000000-0000-4000-8000-000000000011','applied',50);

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



DO $verify$ BEGIN IF NOT EXISTS (SELECT 1 FROM public.race_team_entries WHERE race_id='90000000-0000-4000-8000-000000000001' AND club_id='90000000-0000-4000-8000-000000000011' AND status='under_review' AND commitment_score_snapshot=50) THEN RAISE EXCEPTION 'Fixture conversion failed'; END IF; RAISE NOTICE 'PASS: nonempty application conversion'; END $verify$;
-- Verify both public entry points reject unauthenticated callers.
DO $access$
DECLARE result jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claims','{}',true);
 result := public.submit_race_application_v1('90000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000011');
 IF result->>'error' IS DISTINCT FROM 'auth_required' THEN RAISE EXCEPTION 'Direct access check failed: %',result; END IF;
 result := public.apply_for_race_v1('90000000-0000-4000-8000-000000000001','90000000-0000-4000-8000-000000000011');
 IF result->>'error' IS DISTINCT FROM 'auth_required' THEN RAISE EXCEPTION 'Legacy access check failed: %',result; END IF;
 RAISE NOTICE 'PASS: both application routes reject unauthenticated callers';
END
$access$;
INSERT INTO public.notification_types(code,name,source,icon_name,priority,is_active) VALUES ('RACE_REGISTRATION_V2_APPLIED','Race application received','game','calendar',2,true),('RACE_REGISTRATION_V2_SHORTLISTED','Race preliminary shortlist','game','clock',2,true),('RACE_REGISTRATION_V2_STARTED','Race starts','game','flag',2,true) ON CONFLICT(code) DO NOTHING;
-- Synthetic registered manager; no onboarding side effects.
ALTER TABLE auth.users DISABLE TRIGGER USER;
INSERT INTO auth.users(id,email) VALUES ('90000000-0000-4000-8000-000000000021','registration-fixture@example.invalid');
ALTER TABLE auth.users ENABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
INSERT INTO public.profiles(id,username,email) VALUES ('90000000-0000-4000-8000-000000000021','registration_fixture','registration-fixture@example.invalid');
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.clubs DISABLE TRIGGER USER;
INSERT INTO public.clubs(id,name,country_code,primary_color,secondary_color,club_tier,world_tier,is_ai,is_active,owner_user_id,logo_path) VALUES ('90000000-0000-4000-8000-000000000012','Registration Human Fixture','DE','#112233','#445566','worldteam',1,false,true,'90000000-0000-4000-8000-000000000021','fixtures/human.png');
ALTER TABLE public.clubs ENABLE TRIGGER USER;
DO $human$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 PERFORM set_config('request.jwt.claim.sub','90000000-0000-4000-8000-000000000021',true);
 j := public.submit_race_application_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'true' OR j->>'status' IS DISTINCT FROM 'under_review' THEN RAISE EXCEPTION 'Direct submission failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'Direct status mismatch'; END IF;
 RAISE NOTICE 'PASS: authenticated direct application';
 j := public.apply_for_race_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'true' OR j->>'entry_status' IS DISTINCT FROM 'under_review' THEN RAISE EXCEPTION 'Legacy duplicate failed: %',j; END IF;
 RAISE NOTICE 'PASS: legacy route recognizes existing under_review application';
END
$human$;
DO $legacyfresh$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 -- Reset only the synthetic application to exercise the fresh legacy entry point.
 DELETE FROM public.race_team_entries WHERE race_id=rid AND club_id=cid;
 j := public.apply_for_race_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'true' OR j->>'entry_status' IS DISTINCT FROM 'under_review' THEN RAISE EXCEPTION 'Fresh legacy submission failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'Fresh legacy status mismatch'; END IF;
 RAISE NOTICE 'PASS: fresh legacy application creates under_review';
 j := public.cancel_race_application_v1(rid,cid);
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='withdrawn') THEN RAISE EXCEPTION 'Actual withdrawal failed: %',j; END IF;
 RAISE NOTICE 'PASS: actual withdrawal function sets withdrawn';
 j := public.apply_for_race_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'true' OR j->>'entry_status' IS DISTINCT FROM 'under_review' THEN RAISE EXCEPTION 'Legacy reapplication failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'Reapplication status mismatch'; END IF;
 RAISE NOTICE 'PASS: withdrawn application can return to under_review';
END
$legacyfresh$;
-- Exercise actual automation before closing the fixture race.
DO $autoexec$
DECLARE j jsonb; q jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012'; uid uuid := '90000000-0000-4000-8000-000000000021'; d date := public.get_current_game_date_date(); slot timestamptz := date_bin('2 hours',now(),'2000-01-01 00:00:00+00'::timestamptz);
BEGIN
 IF EXISTS(SELECT 1 FROM private.ppm_six_auto_teams_v1 WHERE enabled) OR EXISTS(SELECT 1 FROM private.ppm_six_auto_log_v1 WHERE at>=slot AND at<slot+interval '2 hours' AND action='application_submitted') THEN RAISE EXCEPTION 'Automation fixture requires empty active configuration and slot'; END IF;
 DELETE FROM public.race_team_entries WHERE race_id=rid AND club_id=cid;
 INSERT INTO private.ppm_six_auto_teams_v1(club_id,owner_user_id,enabled,chance_pct,gap_days) VALUES(cid,uid,true,100,1);
 INSERT INTO private.ppm_six_auto_race_objectives_v1(club_id,slot_started_at,game_date,target_race_id,next_action) VALUES(cid,slot,d,rid,'application_target_planned');
 PERFORM set_config('request.jwt.claim.sub',uid::text,true);
 q:=public.quote_race_application_v1(rid,cid);
 IF q->>'success' IS DISTINCT FROM 'true' OR q->>'can_apply' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'Automation fixture quote not eligible: %',q; END IF;
 j:=private.ppm_six_auto_pursue_one_target_v1(false);
 IF j->>'applications_created' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'Automation submission failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'Automation status mismatch'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.ppm_six_auto_log_v1 WHERE club_id=cid AND race_id=rid AND action='application_submitted' AND at>=slot) THEN RAISE EXCEPTION 'Automation log missing'; END IF;
 j:=private.ppm_six_auto_pursue_one_target_v1(false);
 IF j->>'applications_created' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'Duplicate automation submission: %',j; END IF;
 RAISE NOTICE 'PASS: actual automation submission, canonical status, activity log and duplicate prevention';
END
$autoexec$;

-- Second automation path: local-only controlled clock and minimum roster gate.
DO $eight$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012'; d date := public.get_current_game_date_date(); slot timestamptz := date_bin('3 hours',now(),'2000-01-01 00:00:00+00'::timestamptz);
BEGIN
 DELETE FROM private.ppm_six_auto_log_v1 WHERE club_id=cid;
 DELETE FROM public.race_team_entries WHERE race_id=rid AND club_id=cid;
 DELETE FROM private.ppm_six_auto_race_objectives_v1 WHERE club_id=cid;
 INSERT INTO private.ppm_six_auto_race_objectives_v1(club_id,slot_started_at,game_date,target_race_id,next_action) VALUES(cid,slot,d,rid,'application_target_planned');
 -- The empty fixture has no riders: verify that the real roster gate rejects it.
 j:=private.ppm_eight_auto_pursue_each_target_v1(false);
 IF j->>'status'='paused_until_release' THEN RAISE NOTICE 'Eight-team fixture requires unpaused release configuration'; END IF;
 IF j->>'applications_submitted' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'Unexpected application without eligible roster: %',j; END IF;
 IF EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid) THEN RAISE EXCEPTION 'Unexpected eight-team entry'; END IF;
 RAISE NOTICE 'PASS: eight-team automation does not submit with empty roster or paused release';
END
$eight$;

DO $eightpositive$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012'; resetid uuid; g timestamp := public.get_current_game_timestamp() AT TIME ZONE 'UTC';
BEGIN
 INSERT INTO public.game_world_reset_runs DEFAULT VALUES RETURNING id INTO resetid;
 INSERT INTO public.game_clock_config(id,base_real_at,base_game_at,is_paused) VALUES(true,now(),g,false);
 UPDATE public.game_state SET is_paused=false WHERE id=true;
 INSERT INTO private.ppm_december_2026_release_control_v1(id,reset_run_id,release_at,launched_at,status) VALUES(true,resetid,now(),now(),'launched');
 UPDATE public.race_entry_rules SET min_riders_per_team=0 WHERE race_id=rid;
 j:=private.ppm_eight_auto_pursue_each_target_v1(false);
 IF j->>'applications_submitted' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'Eight-team submission failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'Eight-team status mismatch'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.ppm_six_auto_log_v1 WHERE club_id=cid AND race_id=rid AND action='application_submitted') THEN RAISE EXCEPTION 'Eight-team log missing'; END IF;
 j:=private.ppm_eight_auto_pursue_each_target_v1(false);
 IF j->>'applications_submitted' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'Eight-team duplicate: %',j; END IF;
 RAISE NOTICE 'PASS: eight-team positive application, canonical status, log and duplicate prevention';
END
$eightpositive$;

DO $general$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 DELETE FROM public.race_team_entries WHERE race_id=rid AND club_id=cid;
 DELETE FROM private.ppm_six_auto_log_v1 WHERE club_id=cid;
 UPDATE private.ppm_six_auto_teams_v1 SET last_check_date=NULL,last_application_date=NULL,chance_pct=100 WHERE club_id=cid;
 j:=private.ppm_process_six_auto_teams_v1(false,false);
 IF j->>'applications_submitted' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'General automation submission failed: %',j; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid AND status='under_review') THEN RAISE EXCEPTION 'General automation status mismatch'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.ppm_six_auto_log_v1 WHERE club_id=cid AND race_id=rid AND action='application_submitted') THEN RAISE EXCEPTION 'General automation log missing'; END IF;
 j:=private.ppm_process_six_auto_teams_v1(false,false);
 IF j->>'applications_submitted' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'General automation duplicate: %',j; END IF;
 RAISE NOTICE 'PASS: general automation application, canonical status, log and duplicate prevention';
END
$general$;

DO $closed$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 DELETE FROM public.race_team_entries WHERE race_id=rid AND club_id=cid;
END
$closed$;
DO $deadline$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 UPDATE public.race_entry_rules SET metadata=jsonb_set(metadata,'{registration_v2,application_close_game_at}',to_jsonb((public.get_current_game_timestamp() AT TIME ZONE 'UTC')::text)) WHERE race_id=rid;
 j := public.submit_race_application_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Deadline direct application allowed: %',j; END IF;
 j := public.apply_for_race_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Deadline legacy application allowed: %',j; END IF;
 IF EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid) THEN RAISE EXCEPTION 'Closed window entry created'; END IF;
 RAISE NOTICE 'PASS: both routes reject applications at closing deadline';
END
$deadline$;
DO $cancelled$
DECLARE j jsonb; rid uuid := '90000000-0000-4000-8000-000000000001'; cid uuid := '90000000-0000-4000-8000-000000000012';
BEGIN
 UPDATE public.races SET status='cancelled' WHERE id=rid;
 j := public.submit_race_application_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Cancelled race direct application allowed: %',j; END IF;
 j := public.apply_for_race_v1(rid,cid);
 IF j->>'success' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'Cancelled race legacy application allowed: %',j; END IF;
 IF EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=rid AND club_id=cid) THEN RAISE EXCEPTION 'Cancelled race entry created'; END IF;
 RAISE NOTICE 'PASS: both routes reject new applications to cancelled race';
END
$cancelled$;
DO $automation$
DECLARE x record; d text; j jsonb;
BEGIN
 FOR x IN SELECT * FROM (VALUES
 ('private.ppm_eight_auto_pursue_each_target_v1(boolean)','v_application'),
 ('private.ppm_process_six_auto_teams_v1(boolean,boolean)','application'),
 ('private.ppm_six_auto_pursue_one_target_v1(boolean)','v_application')
 ) AS t(signature,var)
 LOOP
 d:=pg_get_functiondef(x.signature::regprocedure);
 IF strpos(d,'(' || x.var || '->>''entry_status'') IN (''applied'',''under_review'')')=0 THEN RAISE EXCEPTION 'Missing compatibility: %',x.signature; END IF;
 RAISE NOTICE 'PASS: automation compatibility installed for %',x.signature;
 END LOOP;
END
$automation$;
DO $notice$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.notifications n JOIN public.notification_types t ON t.id=n.type_id WHERE t.code='RACE_REGISTRATION_V2_APPLIED') THEN RAISE EXCEPTION 'No application notification created'; END IF;
 RAISE NOTICE 'PASS: application notification persisted';
END
$notice$;

ROLLBACK;
