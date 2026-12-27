-- Synthetic scheduler dependencies. The automatic lineup helper and scheduler
-- themselves are extracted from runtime-finalizer-candidate.sql in CI.
-- Minimal staff inventory required by the production automatic-lineup helper.
CREATE TABLE public.club_staff (
  id uuid PRIMARY KEY,
  club_id uuid NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  team_scope text NOT NULL DEFAULT 'all',
  role_type text NOT NULL
);
ALTER TABLE public.clubs ADD COLUMN is_active boolean DEFAULT true,ADD COLUMN deleted_at timestamptz;
ALTER TABLE public.race_team_entries ADD COLUMN withdrawn_at timestamptz;
ALTER TABLE public.race_entry_rules ADD COLUMN min_riders_per_team int DEFAULT 2,ADD COLUMN max_riders_per_team int DEFAULT 4;
ALTER TABLE public.race_preparations ALTER COLUMN id SET DEFAULT gen_random_uuid(),ADD COLUMN race_team_entry_id uuid,ADD COLUMN locked_at timestamptz,ADD COLUMN rider_count int;
ALTER TABLE public.race_preparation_riders ADD COLUMN id uuid DEFAULT gen_random_uuid() UNIQUE,ADD COLUMN default_equipment_setup_id uuid,ADD COLUMN availability_snapshot_json jsonb DEFAULT '{}',ADD COLUMN metadata jsonb DEFAULT '{}';
ALTER TABLE public.riders ADD COLUMN availability_status text DEFAULT 'fit',ADD COLUMN fatigue int DEFAULT 0,ADD COLUMN unavailable_until date,ADD COLUMN unavailable_reason text;
CREATE TABLE public.rider_health_cases(rider_id uuid,status text,selection_blocked boolean);
CREATE TABLE private.fixture_blocked_resources(club_id uuid,race_id uuid,resource_id uuid,resource_type text);
CREATE FUNCTION public.get_race_preparation_blocked_resources_v1(p_club uuid,p_race uuid,p_prep uuid) RETURNS TABLE(resource_id uuid,resource_type text) LANGUAGE sql STABLE AS $$
 SELECT b.resource_id,b.resource_type FROM private.fixture_blocked_resources b WHERE b.club_id=p_club AND b.race_id=p_race
$$;
CREATE FUNCTION public.race_prep_validate_participating_club_v1(p_owner uuid,p_squad uuid) RETURNS uuid LANGUAGE plpgsql AS $$
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.clubs WHERE id=p_squad AND (id=p_owner OR parent_club_id=p_owner)) THEN RAISE EXCEPTION 'Invalid fixture squad'; END IF;
  RETURN p_squad;
 END
$$;
CREATE FUNCTION public.is_developing_rider_race_eligible_v1(uuid,uuid,date) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT true $$;
CREATE FUNCTION public.race_role_is_captain_v1(text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$ SELECT $1 IN ('team_leader','captain') $$;
-- The fixture contains no nonregular races; fail loudly if the legacy branch is reached.
CREATE FUNCTION public.mark_race_preparation_missed_startlist_v1(uuid,uuid,text) RETURNS jsonb LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'Unexpected nonregular fixture path'; END $$;
INSERT INTO public.notification_types(code,name,source) VALUES('RACE_PLAN_NEEDS_ATTENTION','Race Plan needs attention','game') ON CONFLICT(code) DO NOTHING;
