-- Isolated reconstruction only. No production authorization rows copied.
BEGIN;
CREATE TABLE private.ppm_six_auto_teams_v1 (
 club_id uuid PRIMARY KEY REFERENCES public.clubs(id),
 owner_user_id uuid NOT NULL,
 enabled boolean NOT NULL DEFAULT true,
 chance_pct integer NOT NULL CHECK (chance_pct BETWEEN 0 AND 100),
 gap_days integer NOT NULL CHECK (gap_days BETWEEN 1 AND 30),
 last_application_date date,
 last_check_date date,
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE VIEW private.ppm_automatic_equipment_catalog_v1 AS
 SELECT CASE o.specialization WHEN 'flat' THEN 'sprint' WHEN 'mountain' THEN 'climbing' WHEN 'time_trial' THEN 'time_trial' END AS setup_type,
 o.equipment_category,e.id AS catalog_item_id,e.display_name,e.quality_score,e.durability_score,e.effects
 FROM public.national_team_equipment_options o JOIN public.equipment_catalog e ON e.id=o.catalog_item_id
 WHERE o.is_active IS TRUE AND e.is_active IS TRUE AND e.equipment_kind='durable' AND o.choice_rank=1 AND o.specialization IN ('flat','mountain','time_trial');
REVOKE ALL ON private.ppm_six_auto_teams_v1,private.ppm_automatic_equipment_catalog_v1 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
