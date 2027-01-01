// Disabled by default; review-only integration with already committed worker output.
// This module never reads replay data, changes sporting output, or schedules work.
import {buildTeamReport} from './buildTeamReport.mjs';
import {compactReportSections} from './compactReportSections.mjs';
export const CAPTURE_TEAM='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7';
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const hash=v=>typeof v==='string'&&/^[a-f0-9]{32}$/.test(v);
const phaseKeys=['phase1Opening','phase2Development','phase3Decisive','phase4Finish'];
const bounded=(a,max)=>a==null||(Array.isArray(a)&&a.length<=max);
const size=v=>new TextEncoder().encode(JSON.stringify(v)).byteLength;
export function prepareCommittedCapture({stageId,runId,output,receipt}){
 if(!uuid(stageId)||!uuid(runId)||!uuid(output?.raceId)||output.stageId!==stageId||
 output.contractVersion!=='universal_race_stage_output_v1'||output.applicationManifest?.readyForApplication!==true||
 receipt?.status!=='calculated_hidden'||receipt.stage_id!==stageId||receipt.simulation_run_id!==runId||
 receipt.race_id!==output.raceId||receipt.phase11_manifest_ready!==true||
 receipt.results_published!==false||receipt.official_outputs_persisted!==false||!hash(receipt.output_hash_md5)) return null;
 const rows=output.publication?.stageResults;
 if(!Array.isArray(rows)||rows.length>512)return null;
 const own=rows.filter(r=>r?.teamId===CAPTURE_TEAM);
 if(!own.length||own.length>16||own.some(r=>!uuid(r.riderId)))return null;
 const u=output.universalResult;
 if(u?.validationPassed!==true||!bounded(u.roadCommandResolution?.riders,512)||
 !bounded(u.postStageUpdate?.riderUpdates,512)||!bounded(u.phase9Modifiers?.teams,100)||!bounded(u.riderSuitability,512))return null;
 let ownAttackCount=0;
 for(const k of phaseKeys){
  const p=u.roadRaceResolution?.[k];
  if(p&&(!bounded(p.attackAttempts,4096)||!bounded(p.riderEnergy,512)||!bounded(p.successfulAttackRiderIds,512)||!bounded(p.breakawayRiderIds,512)||!bounded(p.breakawayRiderIdsAtEnd,512)))return null;
  ownAttackCount+=(p?.attackAttempts??[]).filter(r=>r?.teamId===CAPTURE_TEAM).length;
  if(ownAttackCount>256)return null;
 }
 if((u.roadCommandResolution?.riders??[]).some(r=>r?.teamId===CAPTURE_TEAM&&!bounded(r.phases,4)))return null;
 // Only identities required for evidence generation; never copy results, incidents or replay.
 const results=own.map(r=>({team_id:CAPTURE_TEAM,rider_id:r.riderId}));
 const input={teamId:CAPTURE_TEAM,stageId,runId,results,summary:{engineKey:output.engineKey,engineVersion:output.engineVersion,output_snapshot:{universalResult:u}}};
 const report=buildTeamReport(input);
 const sections=compactReportSections({stageId,runId,teamId:CAPTURE_TEAM,report});
 // Reserve headroom for PostgreSQL JSONB's whitespace/canonical text form.
 if(size(sections)>60000)return null;
 return {p_stage_id:stageId,p_team_id:CAPTURE_TEAM,p_run_id:runId,p_output_hash:receipt.output_hash_md5,p_sections:sections};
}
export async function captureCompactAfterSubmit({enabled,stageId,runId,output,receipt,send}){
 if(enabled!==true)return 'disabled';
 try{
  const args=prepareCommittedCapture({stageId,runId,output,receipt});
  if(!args)return 'skipped';
  // send is the trusted worker's one bounded request. Never retry or fail the race.
  return await send(args)===true?'captured':'deferred';
 }catch{return 'skipped';}
}
