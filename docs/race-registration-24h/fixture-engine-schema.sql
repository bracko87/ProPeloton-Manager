-- Synthetic schema needed by the actual engine-facing SQL readers.
ALTER TABLE public.race_preparations ADD COLUMN engine_payload_json jsonb DEFAULT '{}';
ALTER TABLE public.race_preparation_riders ADD COLUMN bonus_snapshot_json jsonb DEFAULT '{}';
ALTER TABLE public.race_stage_plans ADD COLUMN id uuid DEFAULT gen_random_uuid() UNIQUE;
ALTER TABLE public.riders ALTER COLUMN overall TYPE smallint, ALTER COLUMN fatigue TYPE smallint,
 ADD COLUMN display_name text, ADD COLUMN role text DEFAULT 'free_role',
 ADD COLUMN sprint smallint DEFAULT 70,ADD COLUMN climbing smallint DEFAULT 65,
 ADD COLUMN time_trial smallint DEFAULT 68,ADD COLUMN flat smallint DEFAULT 73,
 ADD COLUMN endurance smallint DEFAULT 75,ADD COLUMN recovery smallint DEFAULT 70,
 ADD COLUMN resistance smallint DEFAULT 70,ADD COLUMN race_iq smallint DEFAULT 72,
 ADD COLUMN teamwork smallint DEFAULT 70,ADD COLUMN morale smallint DEFAULT 75;
CREATE TABLE public.national_championship_entries(edition_id uuid,rider_id uuid,club_id_snapshot uuid);
CREATE TABLE public.rider_race_condition(rider_id uuid PRIMARY KEY,race_sharpness int DEFAULT 50);
CREATE TABLE public.race_stage_plan_riders(id uuid DEFAULT gen_random_uuid(),race_stage_plan_id uuid,rider_id uuid,stage_role text,tactic text,rider_stage_snapshot_json jsonb DEFAULT '{}');
CREATE VIEW public.race_participant_teams_v1 AS SELECT *,team_id AS club_id FROM public.race_participant_teams;
-- Do not run repair mutators on this fixture: the test asserts their early guard.
