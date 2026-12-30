// Use only with a trusted server-side PostgreSQL query adapter.
export function createReportRepository(query,{loadRun}={}){
 const read=async(sql,params)=>{const result=await query(sql,params);return result.rows;};
 return {
 async canManageTeam(userId,teamId){
 const rows=await read('select 1 from public.clubs c join auth.users u on u.id=c.owner_user_id where c.id=$1 and c.owner_user_id=$2 and c.deleted_at is null and c.is_ai is false and u.is_anonymous is false',[teamId,userId]);
 return rows.length===1;
 },
 async loadOfficialStage({raceId,stageId,teamId}){
 const results=await read('select race_id,stage_id,simulation_run_id,team_id,rider_id,rider_name_snapshot,rank,status,elapsed_seconds,gap_seconds,finish_points,sprint_points,mountain_points from public.race_stage_results where race_id=$1 and stage_id=$2 and team_id=$3',[raceId,stageId,teamId]);
 const ids=new Set(results.map(r=>r.simulation_run_id));
 if(ids.size!==1||!results[0]?.simulation_run_id) throw new Error('official_run_required');
 const id=results[0].simulation_run_id;
 const runs=loadRun?[await loadRun({raceId,stageId,simulationRunId:id})]:await read('select id,race_id,stage_id,status,result_summary_json from public.race_stage_simulation_runs where id=$1 and race_id=$2 and stage_id=$3',[id,raceId,stageId]);
 const conflicts=await read('select 1 from public.race_stage_results where race_id=$1 and stage_id=$2 and simulation_run_id is distinct from $3 limit 1',[raceId,stageId,id]);
 if(conflicts.length||runs.length!==1) throw new Error('result_run_mismatch');
 const incidentRows=await read('select team_id,rider_id,incident_type,incident_severity,km_marker,phase_number,terrain_type,time_loss_seconds,caused_dnf from public.race_stage_incidents where race_id=$1 and stage_id=$2 and simulation_run_id=$3 and team_id=$4',[raceId,stageId,id,teamId]);
 const publications=await read('select stage_id,calculation_run_id,calculation_status,completion_status,results_published,results_published_at_real from public.race_operations_stage_status_v1 where stage_id=$1',[stageId]);
 if(publications.length!==1) throw new Error('published_run_required');
 return {run:runs[0],results,incidentRows,publication:publications[0]};
 }
 };
}
