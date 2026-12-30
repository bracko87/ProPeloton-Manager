// Candidate: publication clock adapter must supply immutable official completion
// game time, never a browser timestamp or current time substituted for old races.
import {reportExpiresAt,reportIsAvailable} from './reportRetention.mjs';
export async function enqueueAvailableReport({query,key,loadPublicationClock}){
 const {raceId,stageId,teamId,simulationRunId,reportVersion}=key;
 if(reportVersion!==1)throw Error('invalid_report_version');
 const clock=await loadPublicationClock({raceId,stageId,simulationRunId});
 if(!clock||!reportIsAvailable(clock))return {status:'unavailable'};
 const expires=reportExpiresAt(clock.completedGameAt).slice(0,-1);
 const result=await query(`insert into public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at)
 select $1,$2,$3,$4,$5,$6::timestamp
 where $6::timestamp > public._get_current_game_clock_ts()
 and exists(select 1 from public.clubs c join auth.users u on u.id=c.owner_user_id where c.id=$3 and c.deleted_at is null and c.is_ai is false and u.is_anonymous is false)
 and exists(select 1 from public.race_operations_stage_status_v1 p where p.race_id=$1 and p.stage_id=$2 and p.calculation_run_id=$4 and p.results_published is true and p.completion_status='done' and p.calculation_status='done' and p.is_cancelled is false)
 and exists(select 1 from public.race_stage_results s where s.race_id=$1 and s.stage_id=$2 and s.team_id=$3 and s.simulation_run_id=$4)
 on conflict(stage_id,team_id,simulation_run_id,report_version) do nothing returning id`,[raceId,stageId,teamId,simulationRunId,reportVersion,expires]);
 return {status:result.rows.length===1?'queued':'not_queued'};
}
