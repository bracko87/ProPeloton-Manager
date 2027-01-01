import test from 'node:test';
import assert from 'node:assert/strict';
import {projectCompactTeamEvidence,buildCompactTeamReport} from './compactTeamEvidence.mjs';
import {buildTeamReport} from './buildTeamReport.mjs';
const teamId='LECO-fixture',stageId='fixture-stage',runId='official-fixture-run';
const riderId='own-rider', own={teamId,riderId}, other={teamId:'opponent',riderId:'opponent-rider'};
const results=[{team_id:teamId,rider_id:riderId,rider_name_snapshot:'Fixture rider',rank:2,status:'finished'},{team_id:other.teamId,rider_id:other.riderId,rider_name_snapshot:'Private opponent'}];
const incidentRows=[{team_id:teamId,rider_id:riderId,incident_type:'mechanical'},{team_id:other.teamId,rider_id:other.riderId,incident_type:'opponent-only'}];
const phase={phaseNumber:2,savedCommand:'attack',resolvedCommand:'attack',commandEffect:{performanceModifier:2}};
const u={roadCommandResolution:{riders:[{...own,phases:[phase],stageRole:'sprinter'},{...other,phases:[phase]}]},postStageUpdate:{riderUpdates:[{...own,startEnergy:100,finishEnergy:56,estimatedDaysToFullRecovery:1},{...other,estimatedDaysToFullRecovery:9}]},phase9Modifiers:{teams:[{teamId,sources:{staffSupportPoints:3,supplyEnergySavingPct:2,equipmentPerformanceBonusPoints:4}},{teamId:other.teamId,sources:{staffSupportPoints:99}}]},roadRaceResolution:{phase2Development:{successfulAttackRiderIds:[riderId,other.riderId],attackAttempts:[{...own,attackSucceeded:true},{...other,attackSucceeded:false}],riderEnergy:[{...own,startEnergy:100,energyAfterPhase:90},{...other,startEnergy:100,energyAfterPhase:1}]}},replayTimeline:['private-opponent-replay']};
const input={teamId,stageId,runId,results,incidentRows,summary:{engineVersion:'fixture-v1',output_snapshot:{universalResult:u}}};
const projection=projectCompactTeamEvidence(input);
test('same evidenced report, no snapshot or competing team retained',()=>{
 assert.deepEqual(buildCompactTeamReport({...input,projection}),buildTeamReport(input));
 const report=buildCompactTeamReport({...input,projection});
 assert.equal(report.tactics[0].status,'effective');
 assert.equal(report.recovery[0].estimatedDaysToFullRecovery,1);
 assert.equal(report.resources[0].supplyEnergySavingPct,2);
 assert.equal(report.resources[0].equipmentPerformanceBonusPoints,4);
 assert.equal(report.incidents.length,1);
 const payload=JSON.stringify(projection);
 assert.doesNotMatch(payload,/opponent|replayTimeline|output_snapshot|rider_name_snapshot|incident_type/);
 assert.equal(projection.results,undefined);
 console.log('Compact fixture bytes:',new TextEncoder().encode(payload).byteLength);
});
test('reject incorrect scope or changed roster',()=>{
 assert.throws(()=>buildCompactTeamReport({...input,runId:'other-run',projection}),/scope_mismatch/);
 assert.throws(()=>buildCompactTeamReport({...input,results:[...results,{team_id:teamId,rider_id:'new-rider'}],projection}),/roster_mismatch/);
 assert.throws(()=>buildCompactTeamReport({...input,projection:{...projection,commands:[{riderId:other.riderId,phases:[]}]}}),/rider_scope/);
});
test('absent evidence remains absent; large payload fails closed',()=>{
 const partial=projectCompactTeamEvidence({...input,summary:{output_snapshot:{universalResult:{}}}});
 const report=buildCompactTeamReport({...input,projection:partial});
 assert.deepEqual(report.tactics,[]);assert.deepEqual(report.recovery,[]);assert.deepEqual(report.resources,[]);
 assert.throws(()=>projectCompactTeamEvidence({...input,summary:{}}),/source_missing/);
 assert.throws(()=>projectCompactTeamEvidence({...input,summary:{output_snapshot:{universalResult:{roadCommandResolution:{riders:[{...own,phases:[{...phase,savedCommand:'x'.repeat(70000)}]}]}}}}}),/byte_limit/);
});
