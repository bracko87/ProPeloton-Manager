import {validateOfficialRun} from './validateOfficialRun.mjs';
import {buildTeamReport} from './buildTeamReport.mjs';
// Server-only adapter contract. Identity must come from verified server session.
// Repository methods must enforce authoritative ownership and official result selection.
export async function generateAuthorizedReport({identity,teamId,raceId,stageId,repository}){
 if(!identity?.userId||!teamId||!raceId||!stageId) throw new Error('authorization_required');
 if(await repository.canManageTeam(identity.userId,teamId)!==true) throw new Error('authorization_required');
 const {run,results,incidentRows,publication}=await repository.loadOfficialStage({raceId,stageId,teamId});
 validateOfficialRun({run,results,raceId,stageId,publication});
 if(!results.some(r=>r.team_id===teamId)) throw new Error('participation_required');
 const report=buildTeamReport({teamId,summary:run.result_summary_json,results,incidentRows});
 return {raceId,stageId,simulationRunId:run.id,report};
}
