-- Private review only. Preserve the existing pilot without regenerating or deleting it.
BEGIN;
-- The existing explicitly approved cache pilot is the only initial rollout scope.
INSERT INTO private.stage_report_pilot_teams_v2(team_id)
SELECT DISTINCT team_id FROM private.stage_report_pilot_v1
ON CONFLICT DO NOTHING;
INSERT INTO public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
SELECT p.race_id,p.stage_id,p.team_id,p.simulation_run_id,1,p.report_data,
 LEAST(p.expires_game_at,(a.details->>'official_results_reveal_game_at')::timestamp+interval '10 days')
FROM private.stage_report_pilot_v1 p
JOIN public.race_stage_automation_state a ON a.stage_id=p.stage_id AND a.race_id=p.race_id AND a.simulation_run_id=p.simulation_run_id
WHERE a.last_status='published' AND a.last_published_at IS NOT NULL
AND a.details->'results_published'='true'::jsonb AND a.details->'official_outputs_persisted'='true'::jsonb
AND a.details->'publication_pending'='false'::jsonb
AND LEAST(p.expires_game_at,(a.details->>'official_results_reveal_game_at')::timestamp+interval '10 days')>public._get_current_game_clock_ts()
ON CONFLICT(stage_id,team_id,simulation_run_id,report_version) DO NOTHING;
COMMIT;
