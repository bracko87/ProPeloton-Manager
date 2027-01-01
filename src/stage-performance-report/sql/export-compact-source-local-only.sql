-- LOCAL DATABASE COPY ONLY. Never execute against hosted PPM.
-- psql -qAt -v stage_id=<official-stage-uuid> -f this-file.sql
BEGIN READ ONLY;
SET LOCAL statement_timeout='30s';
SELECT jsonb_build_object(
 'stageId',a.stage_id,'runId',a.simulation_run_id,'teamId','efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7',
 'summary',r.result_summary_json,
 'results',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) FROM
  (SELECT team_id,rider_id,rider_name_snapshot,rank,status,elapsed_seconds,gap_seconds,finish_points,sprint_points,mountain_points
   FROM public.race_stage_results WHERE simulation_run_id=a.simulation_run_id AND race_id=a.race_id AND stage_id=a.stage_id AND team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7' LIMIT 17)x),
 'incidentRows',(SELECT coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) FROM
  (SELECT team_id,rider_id,incident_type,incident_severity,km_marker,phase_number,terrain_type,time_loss_seconds,caused_dnf
   FROM public.race_stage_incidents WHERE simulation_run_id=a.simulation_run_id AND race_id=a.race_id AND stage_id=a.stage_id AND team_id='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7' LIMIT 65)x))
FROM public.race_stage_automation_state a
JOIN public.race_stage_authoritative_runs o ON o.stage_id=a.stage_id AND o.race_id=a.race_id AND o.simulation_run_id=a.simulation_run_id
JOIN public.race_stage_simulation_runs r ON r.id=a.simulation_run_id AND r.stage_id=a.stage_id AND r.race_id=a.race_id AND r.status='completed'
WHERE a.stage_id=:'stage_id'::uuid AND a.last_status='published' AND a.last_published_at IS NOT NULL
AND a.details->'results_published'='true'::jsonb AND a.details->'official_outputs_persisted'='true'::jsonb AND a.details->'publication_pending'='false'::jsonb;
COMMIT;
