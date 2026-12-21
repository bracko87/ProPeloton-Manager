-- Read only, after disabled installation
with target as (
  select 'd5c73ef5-1124-4a32-ba71-464f9a98b608'::uuid as id
)
select public.get_current_game_timestamp() game_time,
       public.race_stage_planned_start_game_at_v1(t.id) scheduled_start,
       p.revision approved_source,p.frozen_roles is not null roles_frozen,
       m.candidate old_pilot, a.last_status, a.simulation_run_id selected_run,
       sc.step,sc.status safe_status, r.id run_id,r.status,
       r.result_summary_json->>'calculation_status' calculation,
       r.result_summary_json#>>'{output_snapshot,verification,engineLaneV1}' lane,
       r.result_summary_json#>>'{output_snapshot,verification,primarySourceCommit}' actual_source,
       r.result_summary_json#>>'{output_snapshot,verification,terrainPilotSynchronized}' synchronized,
       o.simulation_run_id official_run,
       (select count(*) from public.race_stage_results where stage_id=t.id) result_rows,
       (select count(*) from public.race_stage_point_results where stage_id=t.id) point_rows
from target t
left join private.v1_line_pilot p on p.stage_id=t.id
left join private.mountain_route_v1 m on m.stage_id=t.id
left join public.race_stage_automation_state a on a.stage_id=t.id
left join public.race_stage_authoritative_runs o on o.stage_id=t.id
left join public.race_stage_simulation_runs r on r.stage_id=t.id
left join public.race_stage_safe_calculation_v1 sc on sc.stage_id=t.id and sc.simulation_run_id=r.id
order by r.created_at desc;
