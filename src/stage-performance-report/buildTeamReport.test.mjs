import test from 'node:test';
import assert from 'node:assert/strict';
import {buildTeamReport} from './buildTeamReport.mjs';
const results=[{team_id:'a',rider_id:'r1',rank:2},{team_id:'b',rider_id:'PRIVATE',rank:1}];
test('assembled historical report remains team scoped',()=>{
 const r=buildTeamReport({teamId:'a',results});
 assert.equal(r.results.length,1);assert.equal(r.results[0].rider_id,'r1');assert.equal(r.incidentEvidenceAvailable,false);assert.deepEqual(r.recommendations,[]);assert.ok(!JSON.stringify(r).includes('PRIVATE'));
});
test('assembled report rejects nonparticipant',()=>assert.throws(()=>buildTeamReport({teamId:'c',results}),/participation_required/));
test('assembled report includes deterministic recovery recommendations',()=>{
 const input={teamId:'a',results,summary:{output_snapshot:{universalResult:{postStageUpdate:{riderUpdates:[{teamId:'a',riderId:'r1',estimatedDaysToFullRecovery:2},{teamId:'b',riderId:'PRIVATE',estimatedDaysToFullRecovery:9}]}}}}};
 const r=buildTeamReport(input);assert.deepEqual(r,buildTeamReport(input));assert.equal(r.recommendations.length,1);assert.equal(r.recommendations[0].evidence[0].details.estimatedDays,2);assert.ok(!JSON.stringify(r).includes('PRIVATE'));
});
