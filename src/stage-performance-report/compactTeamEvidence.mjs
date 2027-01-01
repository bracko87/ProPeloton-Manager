// PRIVATE prototype only. Call with an already-resident authoritative snapshot,
// never fetch a snapshot from storage for this projection. No engine/scheduler wiring.
import {extractTeamEvidence} from './extractTeamEvidence.mjs';
import {assembleTeamEvidenceReport} from './buildTeamReport.mjs';
const LIMIT_BYTES=65536, MAX_RIDERS=16;
const fields=['engine','commands','recovery','resources','suitability','events','attackAttempts','phaseEnergy'];
const arrays=fields.filter(k=>k!=='engine');
const roster=e=>e.results.map(r=>r.rider_id).sort();
const bytes=e=>new TextEncoder().encode(JSON.stringify(e)).byteLength;
function checkScope({teamId,stageId,runId}){
 if (![teamId,stageId,runId].every(v=>typeof v==='string'&&v.length>0&&v.length<=64)) throw Error('compact_scope_required');
}
function validate(e){
 if(!Array.isArray(e.participantIds)||e.participantIds.length<1||e.participantIds.length>MAX_RIDERS||
 new Set(e.participantIds).size!==e.participantIds.length||
 !e.participantIds.every(id=>typeof id==='string'&&id.length>0&&id.length<=64))throw Error('compact_roster_invalid');
 const ids=new Set(e.participantIds);
 for(const k of arrays){
  if(!Array.isArray(e[k]))throw Error('compact_shape_invalid');
  const limit=k==='resources'?1:k==='attackAttempts'?256:['events','phaseEnergy'].includes(k)?MAX_RIDERS*4:MAX_RIDERS;
  if(e[k].length>limit)throw Error('compact_row_limit');
  if(k!=='resources'&&e[k].some(r=>!ids.has(r?.riderId)))throw Error('compact_rider_scope');
 }
 for(const r of e.commands)if(!Array.isArray(r.phases)||r.phases.length>4)throw Error('compact_phase_limit');
 if(bytes(e)>LIMIT_BYTES)throw Error('compact_byte_limit');
}
// The trusted publisher must supply the official run identity. This function
// neither establishes authority nor writes; the integration must enforce both.
export function projectCompactTeamEvidence({teamId,stageId,runId,summary,results}){
 checkScope({teamId,stageId,runId});
 if(!summary?.output_snapshot?.universalResult)throw Error('compact_source_missing');
 const e=extractTeamEvidence({teamId,summary,results});
 const out={version:1,teamId,stageId,runId,participantIds:roster(e)};
 for(const k of fields)out[k]=e[k];
 validate(out);
 return out;
}
// Accept only a trusted, server-stored projection, never a browser payload.
// The official result/incident rows remain the authoritative source for those fields.
export function buildCompactTeamReport({teamId,stageId,runId,projection,results,incidentRows}){
 checkScope({teamId,stageId,runId});
 if(projection?.version!==1||projection.teamId!==teamId||projection.stageId!==stageId||projection.runId!==runId)throw Error('compact_scope_mismatch');
 validate(projection);
 const e=extractTeamEvidence({teamId,results,incidentRows});
 if(JSON.stringify(roster(e))!==JSON.stringify(projection.participantIds))throw Error('compact_roster_mismatch');
 for(const k of fields)e[k]=projection[k];
 e.coverage={commands:e.commands.length,recovery:e.recovery.length,resources:e.resources.length,participants:e.results.length};
 return assembleTeamEvidenceReport(e);
}
