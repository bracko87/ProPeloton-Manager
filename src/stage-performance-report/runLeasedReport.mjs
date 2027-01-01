import {validateOfficialRun} from './validateOfficialRun.mjs';
import {buildTeamReport} from './buildTeamReport.mjs';
// rpc must be a trusted server-only adapter. Evidence RPC is a pending SQL contract.
export async function runLeasedReport(rpc,scope){
 const claim=scope?await rpc('claim_clicked_stage_report_v1',{p_stage_id:scope.stageId,p_team_id:scope.teamId,p_user_id:scope.userId}):await rpc('claim_stage_report_job_v1',{});
 if(claim?.status!=='claimed')return {status:claim?.status??'unavailable'};
 const j=claim.job;
 if(!j?.id||!j.lease_token)throw Error('invalid_claim');
 const defer=()=>rpc('defer_stage_report_job_v1',{p_job_id:j.id,p_token:j.lease_token});
 const finish=async p_report=>{
   const result=await rpc('finish_stage_report_job_v1',{p_job_id:j.id,p_token:j.lease_token,p_report});
   if(result?.status==='deferred'){await defer();return result;}
   return result;
 };
 let report;
 try{
 const e=await rpc('load_stage_report_evidence_v1',{p_job_id:j.id,p_token:j.lease_token});
 if(e?.status==='deferred'||e?.status==='busy')return defer();
 if(e?.status!=='ready'||e.run?.id!==j.simulation_run_id||j.report_version!==1)throw Error('invalid_evidence');
 validateOfficialRun({run:e.run,results:e.results,publication:e.publication,raceId:j.race_id,stageId:j.stage_id});
 report=buildTeamReport({teamId:j.team_id,summary:e.run.result_summary_json,results:e.results,incidentRows:e.incidentRows});
 }catch{return finish(null);}
 return finish(report);
}

