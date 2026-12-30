// Internal service only. Caller must authorize and resolve official run first.
export function createReportCache(query){
 const key=k=>{if(!k.raceId||!k.stageId||!k.teamId||!k.simulationRunId||!Number.isInteger(k.reportVersion)||k.reportVersion<1)throw new Error('invalid_report_key');return [k.raceId,k.stageId,k.teamId,k.simulationRunId,k.reportVersion];};
 async function get(k){
 const {rows}=await query('select report_data from public.race_stage_team_reports where race_id=$1 and stage_id=$2 and team_id=$3 and simulation_run_id=$4 and report_version=$5'+(k.retention?' and expires_game_at > public._get_current_game_clock_ts()':''),key(k));
 return rows[0]?.report_data??null;
 }
 async function put(k,report){
 const params=key(k);
 if(report?.teamId!==k.teamId||report?.reportVersion!==k.reportVersion)throw new Error('report_key_mismatch');
 const {rows}=await query(k.retention?`insert into public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at)
 select $1,$2,$3,$4,$5,$6::jsonb,j.expires_game_at from public.race_stage_team_report_jobs j
 where j.race_id=$1 and j.stage_id=$2 and j.team_id=$3 and j.simulation_run_id=$4 and j.report_version=$5 and j.status='pending' and j.expires_game_at > public._get_current_game_clock_ts()
 on conflict(stage_id,team_id,simulation_run_id,report_version) do nothing returning report_data`:'insert into public.race_stage_team_reports (race_id,stage_id,team_id,simulation_run_id,report_version,report_data) values ($1,$2,$3,$4,$5,$6::jsonb) on conflict (stage_id,team_id,simulation_run_id,report_version) do nothing returning report_data',[...params,JSON.stringify(report)]);
 if(rows.length)return rows[0].report_data;
 const existing=await get(k);
 if(existing===null)throw new Error('report_cache_conflict');
 return existing;
 }
 return {get,put};
}
