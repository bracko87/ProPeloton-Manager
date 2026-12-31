import {createStageEvidenceCache} from './createStageEvidenceCache.mjs';
import {createReportRepository} from './createReportRepository.mjs';
import {validateOfficialRun} from './validateOfficialRun.mjs';
import {buildTeamReport} from './buildTeamReport.mjs';
import {processNextReportJob} from './processNextReportJob.mjs';
// Internal worker only. Each invocation is bounded; never expose raw evidence.
export async function processReportBatch({withTransaction,canRun,maxJobs=3,retention=true,maxBytes=32*1024*1024}){
 if(!Number.isInteger(maxJobs)||maxJobs<1||maxJobs>5)throw Error('invalid_batch_size');
 let activeQuery;
 const cache=createStageEvidenceCache({maxBytes,load:async k=>{
 const {rows}=await activeQuery('select id,race_id,stage_id,status,result_summary_json from public.race_stage_simulation_runs where id=$1 and race_id=$2 and stage_id=$3',[k.simulationRunId,k.raceId,k.stageId]);
 if(rows.length!==1)throw Error('official_run_required');
 return rows[0];
 }});
 const outcomes=[];
 try{
 for(let i=0;i<maxJobs;i++){
 const outcome=await processNextReportJob({withTransaction,canRun,retention,generate:async({query,key})=>{
 const {rows}=await query('select c.owner_user_id from public.clubs c join auth.users u on u.id=c.owner_user_id where c.id=$1 and c.deleted_at is null and c.is_ai is false and u.is_anonymous is false',[key.teamId]);
 if(rows.length!==1)throw Error('team_ineligible');
 activeQuery=query;
 try{
 const repo=createReportRepository(query,{loadRun:k=>cache.get(k)});
 const {run,results,incidentRows,publication}=await repo.loadOfficialStage(key);
 if(run.id!==key.simulationRunId||key.reportVersion!==1)throw Error('job_run_mismatch');
 validateOfficialRun({...key,run,results,publication});
 return buildTeamReport({teamId:key.teamId,summary:run.result_summary_json,results,incidentRows});
 }finally{activeQuery=undefined;}
 }});
 outcomes.push(outcome);
 if(outcome.status!=='completed')break;
 }
 return outcomes;
 }finally{cache.clear();}
}
