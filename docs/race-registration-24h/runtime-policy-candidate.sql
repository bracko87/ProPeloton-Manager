-- DRAFT ONLY: no automatic opt-in. Test on a disposable database before migration.
-- This file and runtime-hooks-candidate.sql are a coordinated candidate.
BEGIN;
CREATE OR REPLACE FUNCTION private.registration_v2_enabled(p_race_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path TO 'public','private','pg_temp' AS $$
 SELECT coalesce((SELECT metadata #>> '{registration_v2,version}'='2' FROM public.race_entry_rules WHERE race_id=p_race_id),false)
$$;
CREATE OR REPLACE FUNCTION private.registration_v2_stage1_at(p_race_id uuid)
RETURNS timestamp LANGUAGE sql STABLE SET search_path TO 'public','private','pg_temp' AS $$
 SELECT coalesce(
   (SELECT rs.stage_date::timestamp + make_interval(hours=>coalesce(rs.planned_start_hour_number,r.planned_start_hour_number),mins=>coalesce(rs.planned_start_minute,r.planned_start_minute,0))
    FROM public.race_stages rs WHERE rs.race_id=r.id ORDER BY rs.stage_number LIMIT 1),
   r.start_date::timestamp+make_interval(hours=>r.planned_start_hour_number,mins=>coalesce(r.planned_start_minute,0)))
 FROM public.races r WHERE r.id=p_race_id
$$;

-- Shared quote timing predicate. All clocks are wall-clock game timestamps.
CREATE OR REPLACE FUNCTION private.registration_v2_quote_closed(
  p_now timestamp,p_lock timestamp,p_start timestamp,p_trusted_finalizer boolean)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $$
 SELECT CASE
   WHEN p_now IS NULL OR p_lock IS NULL OR p_start IS NULL OR p_lock>=p_start THEN true
   WHEN p_now<p_lock THEN false
   WHEN coalesce(p_trusted_finalizer,false) AND p_now<p_start THEN false
   ELSE true END
$$;
REVOKE ALL ON FUNCTION private.registration_v2_quote_closed(timestamp,timestamp,timestamp,boolean) FROM PUBLIC,anon,authenticated;

-- Explicit opt-in; preserve existing final decisions and active preparation records.
-- Two game days' notice is a conservative proposed rollout guard.
CREATE OR REPLACE FUNCTION private.registration_v2_enable_race(p_race_id uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rr public.race_entry_rules%rowtype; r public.races%rowtype;
  v_now timestamp; v_start timestamp; v_season_start date; v_open date; v_close date;
  v_old_open date; v_old_close date; v_preliminary date; v_lock timestamp; v_early boolean; v_policy jsonb;
BEGIN
  SELECT * INTO rr FROM public.race_entry_rules WHERE race_id=p_race_id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('enabled',false,'reason','no_rules'); END IF;
  SELECT * INTO r FROM public.races WHERE id=p_race_id;
  IF NOT FOUND OR r.status<>'scheduled'
    OR r.category NOT IN ('1.1','1.2','1.HC','1.Pro','1.UWT','2.1','2.2','2.HC','2.Pro','2.UWT')
    OR NOT public.club_race_application_allowed_v1(p_race_id)
    OR lower(coalesce(r.metadata->>'team_list_announcement_finalized','false')) IN ('true','1','yes')
    OR rr.applications_status NOT IN ('scheduled','not_open','open')
    OR EXISTS(SELECT 1 FROM public.race_team_entries WHERE race_id=p_race_id AND status IN ('accepted','confirmed'))
    OR EXISTS(SELECT 1 FROM public.race_preparations WHERE race_id=p_race_id)
  THEN RETURN jsonb_build_object('enabled',false,'reason','protected_race'); END IF;
  IF private.registration_v2_enabled(p_race_id) THEN RETURN jsonb_build_object('enabled',true,'reason','already_enabled'); END IF;
  v_now:=(public.get_current_game_timestamp() AT TIME ZONE 'UTC');
  v_start:=private.registration_v2_stage1_at(p_race_id);
  IF v_now IS NULL OR v_start IS NULL OR v_start<=v_now THEN RETURN jsonb_build_object('enabled',false,'reason','invalid_or_elapsed_start'); END IF;
  v_early:=extract(month FROM r.start_date)=1 AND extract(day FROM r.start_date)<=15;
  v_season_start:=date_trunc('year',r.start_date)::date;
  v_old_open:=coalesce(public.make_game_rule_date_v1(rr.applications_open_season_number,rr.applications_open_month_number,rr.applications_open_day_number),rr.applications_open_game_date);
  v_old_close:=coalesce(public.make_game_rule_date_v1(rr.applications_close_season_number,rr.applications_close_month_number,rr.applications_close_day_number),rr.applications_close_game_date);
  IF v_old_close IS NULL OR v_old_open IS NULL THEN RETURN jsonb_build_object('enabled',false,'reason','missing_old_dates'); END IF;
  IF v_old_close<=v_now::date THEN RETURN jsonb_build_object('enabled',false,'reason','old_window_elapsed'); END IF;
  v_open:=greatest(v_season_start,r.start_date::date-30);
  v_close:=greatest(v_season_start,r.start_date::date-14);
  v_lock:=v_start-interval '24 hours';
  IF v_early THEN
    v_open:=v_old_open; v_close:=v_old_close; v_lock:=v_start-interval '3 hours';
  ELSE
    IF rr.applications_status='open' OR v_old_open<=v_now::date THEN v_open:=v_old_open; END IF;
    IF v_close<=v_now::date+2 THEN v_close:=v_old_close; END IF;
    IF v_close=r.start_date::date-14 AND r.start_date::date-21>v_now::date
      AND r.start_date::date-21>v_open AND r.start_date::date-21<v_close
      -- The legacy scheduler can mark an empty race reviewed months ahead.
      -- A stale metadata flag alone must not suppress a new D-21 review.
      AND NOT (
        lower(coalesce(r.metadata->>'application_preselection_completed','false')) IN ('true','1','yes')
        AND EXISTS(SELECT 1 FROM public.race_team_entries e
          WHERE e.race_id=p_race_id AND NOT coalesce(e.is_ai_filler,false)
            AND coalesce(e.entry_source,'user')='user'
            AND (coalesce(e.review_round,0)>0 OR e.status IN ('provisionally_accepted','declined','accepted','confirmed')))
      )
    THEN v_preliminary:=r.start_date::date-21; END IF;
  END IF;
  IF v_lock<=v_now OR v_close::timestamp>=v_lock OR v_open>=v_close
    THEN RETURN jsonb_build_object('enabled',false,'reason','insufficient_safe_window'); END IF;
  v_policy:=jsonb_build_object('version',2,'early_january',v_early,
    'application_open_game_at',v_open::timestamp,'application_close_game_at',v_close::timestamp,
    'preliminary_game_at',v_preliminary::timestamp,'final_team_list_game_at',v_close::timestamp,
    'rider_lock_game_at',v_lock,'stage1_start_game_at',v_start,
    'grandfathered_final',NOT v_early AND v_close<>r.start_date::date-14);
  UPDATE public.race_entry_rules SET metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('registration_v2',v_policy)
    WHERE race_id=p_race_id;
  RETURN jsonb_build_object('enabled',true,'timeline',v_policy);
END $$;

CREATE OR REPLACE FUNCTION private.registration_v2_preserve_rules()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE v jsonb; o date; c date; l timestamp;
BEGIN
  IF TG_OP='UPDATE' AND OLD.metadata #>> '{registration_v2,version}'='2'
    AND coalesce(NEW.metadata #>> '{registration_v2,version}','')<>'2' THEN
    NEW.metadata:=coalesce(NEW.metadata,'{}'::jsonb)||jsonb_build_object('registration_v2',OLD.metadata->'registration_v2');
  END IF;
  v:=NEW.metadata->'registration_v2';
  IF coalesce(v->>'version','')<>'2' THEN RETURN NEW; END IF;
  o:=(v->>'application_open_game_at')::date; c:=(v->>'application_close_game_at')::date;
  l:=(v->>'rider_lock_game_at')::timestamp;
  NEW.applications_open_game_date:=o; NEW.applications_close_game_date:=c;
  NEW.applications_open_season_number:=extract(year FROM o)::int-1999;
  NEW.applications_open_month_number:=extract(month FROM o)::int; NEW.applications_open_day_number:=extract(day FROM o)::int;
  NEW.applications_close_season_number:=extract(year FROM c)::int-1999;
  NEW.applications_close_month_number:=extract(month FROM c)::int; NEW.applications_close_day_number:=extract(day FROM c)::int;
  NEW.team_list_announcement_season_number:=NEW.applications_close_season_number;
  NEW.team_list_announcement_month_number:=NEW.applications_close_month_number;
  NEW.team_list_announcement_day_number:=NEW.applications_close_day_number;
  NEW.ai_fill_deadline_season_number:=NEW.applications_close_season_number;
  NEW.ai_fill_deadline_month_number:=NEW.applications_close_month_number;
  NEW.ai_fill_deadline_day_number:=NEW.applications_close_day_number;
  NEW.rider_submission_deadline_game_at:=l; NEW.rider_submission_deadline:=l::date;
  NEW.rider_submission_deadline_season_number:=extract(year FROM l)::int-1999;
  NEW.rider_submission_deadline_month_number:=extract(month FROM l)::int;
  NEW.rider_submission_deadline_day_number:=extract(day FROM l)::int;
  NEW.application_deadline_policy:=CASE WHEN v->>'early_january'='true' THEN 'january_early_extended' ELSE 'registration_v2_30_21_14_1' END;
  RETURN NEW;
END $$;
CREATE TRIGGER zzzz_registration_v2_preserve_rules BEFORE INSERT OR UPDATE ON public.race_entry_rules
FOR EACH ROW EXECUTE FUNCTION private.registration_v2_preserve_rules();

-- Keep existing UWT 80/20 sporting quotas and apply the 110% cap per eligible pool.
CREATE OR REPLACE FUNCTION private.registration_v2_review_one(p_race_id uuid)
RETURNS integer LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rr public.race_entry_rules%rowtype; r public.races%rowtype; v jsonb; v_now timestamp;
  target int; cap int; pro_target int; pro_cap int; world_cap int; changed int;
BEGIN
  SELECT * INTO rr FROM public.race_entry_rules WHERE race_id=p_race_id FOR UPDATE;
  IF NOT FOUND OR rr.metadata #>> '{registration_v2,version}' IS DISTINCT FROM '2' THEN RETURN 0; END IF;
  SELECT * INTO r FROM public.races WHERE id=p_race_id;
  v:=rr.metadata->'registration_v2'; v_now:=(public.get_current_game_timestamp() AT TIME ZONE 'UTC');
  IF r.status<>'scheduled' OR v->>'preliminary_game_at' IS NULL OR v_now IS NULL
    OR v_now<(v->>'preliminary_game_at')::timestamp OR v_now>=(v->>'application_close_game_at')::timestamp
    OR lower(coalesce(r.metadata->>'team_list_announcement_finalized','false')) IN ('true','1','yes')
  THEN RETURN 0; END IF;
  target:=least(rr.target_teams,rr.max_teams); IF target<1 THEN RAISE EXCEPTION 'Invalid race target'; END IF;
  cap:=target+target/10; pro_target:=round(target::numeric*0.20)::int;
  pro_cap:=pro_target+pro_target/10; world_cap:=cap-pro_cap;
  UPDATE public.race_team_entries e SET
    commitment_score_snapshot=coalesce(e.commitment_score_snapshot,public.get_or_create_club_race_commitment_score_v1(e.club_id)),
    acceptance_score=coalesce(e.acceptance_score,coalesce(e.commitment_score_snapshot,public.get_or_create_club_race_commitment_score_v1(e.club_id),50)+random()*10)
  WHERE e.race_id=p_race_id AND e.status IN ('applied','under_review','provisionally_accepted')
    AND NOT e.is_ai_filler AND lower(e.entry_source) NOT IN ('ai','ai_fill','ai_filler') AND e.acceptance_score IS NULL;
  WITH pool AS (
    SELECT e.id,e.acceptance_score,e.created_at,
      CASE WHEN r.category IN ('1.UWT','2.UWT') THEN
        CASE WHEN c.club_tier::text='worldteam' THEN 'worldteam'
             WHEN c.club_tier::text='proteam' AND coalesce(public.race_ai_geographic_priority_v1(r.country_code,c.country_code),3)<=2 THEN 'proteam'
             ELSE 'ineligible' END
      ELSE 'regular' END AS grp
    FROM public.race_team_entries e JOIN public.clubs c ON c.id=e.club_id
    WHERE e.race_id=p_race_id AND e.status IN ('applied','under_review','provisionally_accepted')
      AND NOT e.is_ai_filler AND lower(e.entry_source) NOT IN ('ai','ai_fill','ai_filler')
  ), accepted AS (
    SELECT count(*)::int AS all_accepted,count(*) FILTER(WHERE c.club_tier::text='worldteam')::int AS world_accepted,
      count(*) FILTER(WHERE c.club_tier::text='proteam')::int AS pro_accepted
    FROM public.race_team_entries e JOIN public.clubs c ON c.id=e.club_id
    WHERE e.race_id=p_race_id AND e.status IN ('accepted','confirmed')
  ), ranked AS (
    SELECT pool.*,row_number() OVER(PARTITION BY grp ORDER BY coalesce(acceptance_score,0) DESC,created_at,id) AS rn
    FROM pool
  ), decision AS (
    SELECT ranked.id, ranked.rn<=greatest(0,CASE grp WHEN 'regular' THEN cap-accepted.all_accepted
       WHEN 'worldteam' THEN world_cap-accepted.world_accepted
       WHEN 'proteam' THEN pro_cap-accepted.pro_accepted ELSE 0 END) AS keep
    FROM ranked CROSS JOIN accepted
  )
  UPDATE public.race_team_entries e SET
    status=CASE WHEN d.keep THEN 'under_review' ELSE 'declined' END,
    decision_reason=CASE WHEN d.keep THEN 'Registration v2 shortlist: pending final selection.' ELSE 'Registration v2 preliminary rejection: outside shortlist capacity.' END,
    review_round=1,reviewed_at=now(),final_decision_at=CASE WHEN d.keep THEN NULL ELSE now() END,updated_at=now()
  FROM decision d WHERE e.id=d.id
    AND (e.status IS DISTINCT FROM CASE WHEN d.keep THEN 'under_review' ELSE 'declined' END
      OR e.decision_reason IS DISTINCT FROM CASE WHEN d.keep THEN 'Registration v2 shortlist: pending final selection.' ELSE 'Registration v2 preliminary rejection: outside shortlist capacity.' END);
  GET DIAGNOSTICS changed=ROW_COUNT;
  RETURN changed;
END $$;
CREATE OR REPLACE FUNCTION private.registration_v2_review_due()
RETURNS integer LANGUAGE plpgsql SET search_path TO 'public','private','pg_temp' AS $$
DECLARE rec record; n int:=0; v_now timestamp:=(public.get_current_game_timestamp() AT TIME ZONE 'UTC');
BEGIN
  FOR rec IN SELECT rr.race_id FROM public.race_entry_rules rr JOIN public.races r ON r.id=rr.race_id
    WHERE r.status='scheduled' AND rr.metadata #>> '{registration_v2,version}'='2'
      AND (rr.metadata #>> '{registration_v2,preliminary_game_at}')::timestamp<=v_now
      AND (rr.metadata #>> '{registration_v2,application_close_game_at}')::timestamp>v_now
    ORDER BY r.start_date,rr.race_id FOR UPDATE OF rr SKIP LOCKED
  LOOP n:=n+private.registration_v2_review_one(rec.race_id); END LOOP;
  RETURN n;
END $$;
REVOKE ALL ON FUNCTION private.registration_v2_enabled(uuid),private.registration_v2_stage1_at(uuid),private.registration_v2_enable_race(uuid),private.registration_v2_preserve_rules(),private.registration_v2_review_one(uuid),private.registration_v2_review_due() FROM PUBLIC,anon,authenticated;
-- Owner-only helper; invoked through existing SECURITY DEFINER scheduler.
REVOKE ALL ON FUNCTION private.registration_v2_enable_race(uuid) FROM service_role;
COMMIT;
