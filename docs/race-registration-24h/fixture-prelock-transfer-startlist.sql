\set ON_ERROR_STOP on
-- Use a freshly created disposable database. Do not run against production.
DO $$ BEGIN IF current_database() <> 'transfer_startlist_fixture' THEN RAISE EXCEPTION 'Disposable fixture DB required'; END IF; END $$;
CREATE SCHEMA private;
DO $$ BEGIN CREATE ROLE anon NOLOGIN; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE authenticated NOLOGIN; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE service_role NOLOGIN; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
CREATE TABLE private.clock(t timestamptz);
INSERT INTO private.clock VALUES('2000-02-04 11:55+00');
CREATE FUNCTION public.get_current_game_timestamp() RETURNS timestamptz LANGUAGE sql STABLE AS $$SELECT t FROM private.clock$$;
CREATE TABLE public.races(id uuid PRIMARY KEY,status text,category text,start_date date);
CREATE TABLE public.race_entry_rules(race_id uuid,min_riders_per_team int,rider_submission_deadline_game_at timestamp);
CREATE TABLE public.race_team_entries(id uuid PRIMARY KEY,race_id uuid,club_id uuid,participating_club_id uuid,status text,missed_startlist_at timestamptz,decision_reason text,updated_at timestamptz);
CREATE TABLE public.race_participant_riders(race_id uuid,team_id uuid,rider_id uuid,created_at timestamptz,PRIMARY KEY(race_id,rider_id));
CREATE TABLE public.race_participant_teams(race_id uuid,team_id uuid);
CREATE TABLE public.club_riders(club_id uuid,rider_id uuid);
CREATE TABLE public.rider_transfer_events(rider_id uuid,event_type text,seller_club_id uuid,buyer_club_id uuid,created_at timestamptz);
CREATE TABLE public.race_stages(id uuid,race_id uuid);
CREATE TABLE public.race_stage_simulation_runs(stage_id uuid);
CREATE TABLE public.race_preparations(id uuid,race_id uuid,club_id uuid,status text,startlist_status text,rider_count int,metadata jsonb,updated_at timestamptz,locked_at timestamptz);
CREATE TABLE public.race_preparation_riders(race_preparation_id uuid,rider_id uuid);
CREATE TABLE public.race_stage_plans(race_preparation_id uuid,engine_stage_payload_json jsonb,rider_equipment_json jsonb,rider_roles_json jsonb,rider_individual_tactics_json jsonb,rider_supplies_json jsonb,updated_at timestamptz);
CREATE TABLE public.clubs(id uuid,owner_user_id uuid);
CREATE FUNCTION private.registration_v2_enabled(uuid) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT true $$;
CREATE FUNCTION private.registration_v2_stage1_at(uuid) RETURNS timestamp LANGUAGE sql STABLE AS $$SELECT timestamp '2000-02-05 13:15'$$;
CREATE FUNCTION private.ppm_team_composition_deadline_v1(uuid,uuid,timestamp) RETURNS timestamp LANGUAGE sql STABLE AS $$SELECT $3$$;
CREATE FUNCTION private.registration_v2_keep_rider_keys(jsonb,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT coalesce(jsonb_object_agg(x.key,x.value),'{}') FROM jsonb_each(coalesce($1,'{}')) x JOIN public.race_preparation_riders pr ON pr.race_preparation_id=$2 AND pr.rider_id::text=x.key$$;
CREATE FUNCTION public.race_assign_team_captains_v1(uuid,uuid,boolean) RETURNS jsonb LANGUAGE sql AS $$SELECT '{}'::jsonb$$;
CREATE FUNCTION public.create_user_game_notification_v1(uuid,text,text,text,text,jsonb,text,text) RETURNS void LANGUAGE plpgsql AS $$BEGIN NULL; END$$;
-- Minimal source-patch anchors, not substitutes for the full integration suite.
CREATE FUNCTION public.process_due_race_startlist_deadlines_v1() RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
  -- Dedicated once-per-entry reminder in the 24 game hours before the deadline.
  RETURN '{}'::jsonb;
END;$$;
CREATE TABLE public.blocked(resource_id uuid);
CREATE FUNCTION private.complete_regular_race_lineup_v1(uuid) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE e record; r record; BEGIN
  SELECT NULL::uuid AS race_id,NULL::uuid AS participating_club_id INTO e;
  SELECT NULL::uuid AS id INTO r;
  PERFORM 1 FROM (SELECT 1) dummy WHERE true
    AND NOT EXISTS (SELECT 1 FROM blocked b WHERE b.resource_id=r.id);
  RETURN '{}'::jsonb;
END;$$;
CREATE FUNCTION public.race_startlist_engine_readiness_v1(p_race_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v_pending_human_preparations int:=0; v_current_game_at timestamp:=public.get_current_game_timestamp() AT TIME ZONE 'UTC'; v_ready boolean; v_reason text;
BEGIN
 v_ready:=true
 and v_pending_human_preparations = 0;
 v_reason:=case
 when v_pending_human_preparations > 0 then 'pending'
 else 'ready' end;
 RETURN jsonb_build_object('ready',v_ready,'reason',v_reason);
END;$$;
\i docs/race-registration-24h/runtime-prelock-transfer-startlist-candidate.sql
CREATE FUNCTION private.rid(text) RETURNS uuid LANGUAGE sql IMMUTABLE AS $$SELECT md5($1)::uuid$$;
INSERT INTO public.races VALUES(private.rid('race'),'scheduled','2.Pro','2000-02-05');
INSERT INTO public.race_entry_rules VALUES(private.rid('race'),6,'2000-02-04 12:00');
INSERT INTO public.race_stages VALUES(private.rid('stage'),private.rid('race'));
INSERT INTO public.race_team_entries SELECT private.rid('entry'||n),private.rid('race'),private.rid('club'||n),private.rid('club'||n),'accepted',NULL,NULL,NULL FROM generate_series(1,2) n;
INSERT INTO public.clubs SELECT private.rid('club'||n),NULL FROM generate_series(1,3) n;
INSERT INTO public.race_participant_teams SELECT private.rid('race'),private.rid('club'||n) FROM generate_series(1,2) n;
INSERT INTO public.race_participant_riders SELECT private.rid('race'),private.rid('club'||n),private.rid('rider'||n||'-'||k),'2026-12-23' FROM generate_series(1,2) n CROSS JOIN LATERAL generate_series(1,CASE WHEN n=1 THEN 7 ELSE 6 END) k;
INSERT INTO public.club_riders SELECT CASE WHEN rider_id IN(private.rid('rider1-1'),private.rid('rider2-1')) THEN private.rid('club3') ELSE team_id END,rider_id FROM public.race_participant_riders;
INSERT INTO public.rider_transfer_events VALUES(private.rid('rider1-1'),'transfer_completed',private.rid('club1'),private.rid('club3'),'2026-12-26'),(private.rid('rider2-1'),'transfer_completed',private.rid('club2'),private.rid('club3'),'2026-12-26');
DO $$ DECLARE result jsonb; BEGIN
 result:=private.ppm_process_prelock_transfer_checks_v1();
 IF (SELECT count(*) FROM public.race_participant_riders)<>13 OR (SELECT count(*) FROM public.race_team_entries WHERE status='accepted')<>2 THEN RAISE EXCEPTION 'Pre-lock preview mutated roster'; END IF;
 IF result::text NOT LIKE '%prelock_preview%' THEN RAISE EXCEPTION 'Prelock preview missing: %',result; END IF;
 RAISE NOTICE 'PASS: five-minute preview preserves lineups';
END $$;
UPDATE private.clock SET t='2000-02-04 12:00+00';
DO $$ BEGIN
 IF (public.race_startlist_engine_readiness_v1(private.rid('race'))->>'ready')::boolean THEN RAISE EXCEPTION 'Unresolved stale roster not gated'; END IF;
 PERFORM private.ppm_process_prelock_transfer_checks_v1();
 IF (SELECT count(*) FROM public.race_participant_riders WHERE team_id=private.rid('club1'))<>6 THEN RAISE EXCEPTION '7-to-6 seller not preserved'; END IF;
 IF (SELECT status FROM public.race_team_entries WHERE id=private.rid('entry1'))<>'accepted' THEN RAISE EXCEPTION 'Valid seller withdrawn'; END IF;
 IF (SELECT status FROM public.race_team_entries WHERE id=private.rid('entry2'))<>'missed_startlist' OR EXISTS(SELECT 1 FROM public.race_participant_riders WHERE team_id=private.rid('club2')) THEN RAISE EXCEPTION '6-to-5 seller remains'; END IF;
 IF NOT (public.race_startlist_engine_readiness_v1(private.rid('race'))->>'ready')::boolean THEN RAISE EXCEPTION 'Readiness not restored'; END IF;
 PERFORM private.ppm_process_prelock_transfer_checks_v1();
 IF (SELECT count(*) FROM public.race_participant_riders)<>6 THEN RAISE EXCEPTION 'Not idempotent'; END IF;
 RAISE NOTICE 'PASS: seller 7-to-6 retained, 6-to-5 missed, repeat idempotent, readiness restored';
END $$;
-- Completed/running history cannot be changed even if a stale snapshot appears.
INSERT INTO public.race_stage_simulation_runs VALUES(private.rid('stage'));
INSERT INTO public.race_participant_riders VALUES(private.rid('race'),private.rid('club1'),private.rid('rider1-1'),'2026-12-23');
DO $$ BEGIN
 PERFORM private.ppm_process_prelock_transfer_checks_v1();
 IF NOT EXISTS(SELECT 1 FROM public.race_participant_riders WHERE rider_id=private.rid('rider1-1')) THEN RAISE EXCEPTION 'Already calculated roster changed'; END IF;
 RAISE NOTICE 'PASS: simulation history protected';
END $$;
