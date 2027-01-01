-- Approved limited cache-only pilot. No scheduler, background jobs, triggers, or race-table changes.
-- Store only the explicitly approved team/stage report via a separate bounded data operation.
BEGIN;
SET LOCAL lock_timeout='250ms';
SET LOCAL statement_timeout='5s';
CREATE TABLE private.stage_report_pilot_v1 (
 stage_id uuid NOT NULL,
 team_id uuid NOT NULL,
 race_id uuid NOT NULL,
 simulation_run_id uuid NOT NULL,
 report_data jsonb NOT NULL,
 expires_game_at timestamp without time zone NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(stage_id,team_id),
 CHECK(jsonb_typeof(report_data)='object'),
 CHECK(report_data->>'teamId' IS NOT DISTINCT FROM team_id::text),
 CHECK(report_data->>'reportVersion' IS NOT DISTINCT FROM '1'),
 CHECK(octet_length(report_data::text)<=262144)
);
ALTER TABLE private.stage_report_pilot_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.stage_report_pilot_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.read_my_stage_report_v1(p_stage_id uuid,p_team_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE uid uuid; result jsonb; game_now timestamp;
BEGIN
 uid:=auth.uid();
 IF uid IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.clubs c JOIN auth.users u ON u.id=c.owner_user_id
  WHERE c.id=p_team_id AND c.owner_user_id=uid AND c.deleted_at IS NULL
  AND c.is_ai IS FALSE AND u.is_anonymous IS FALSE
 ) THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 game_now:=public._get_current_game_clock_ts();
 IF game_now IS NULL THEN RETURN jsonb_build_object('status','unavailable'); END IF;
 SELECT jsonb_build_object('status','ready','report',r.report_data,'expiresGameAt',r.expires_game_at)
 INTO result
 FROM private.stage_report_pilot_v1 r
 JOIN public.race_stage_automation_state a ON a.stage_id=r.stage_id
  AND a.race_id=r.race_id AND a.simulation_run_id=r.simulation_run_id
 WHERE r.stage_id=p_stage_id AND r.team_id=p_team_id AND r.expires_game_at>game_now
 AND a.last_status='published' AND a.last_published_at IS NOT NULL
 AND a.details->'results_published'='true'::jsonb
 AND a.details->'official_outputs_persisted'='true'::jsonb
 AND a.details->'publication_pending'='false'::jsonb;
 RETURN coalesce(result,jsonb_build_object('status','unavailable'));
END $$;
REVOKE ALL ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.read_my_stage_report_v1(uuid,uuid) TO authenticated;
COMMIT;

-- Installed only under the explicit cache-pilot approval. No pilot data or user IDs are committed.
-- Full rollout must explicitly replace the read RPC and retire the pilot table after testing.
-- Manual rollback (requires approval): DROP FUNCTION public.read_my_stage_report_v1(uuid,uuid);
-- Then DROP TABLE private.stage_report_pilot_v1; neither operation affects race or scheduler tables.
