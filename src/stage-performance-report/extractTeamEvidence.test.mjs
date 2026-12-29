import test from 'node:test';
import assert from 'node:assert/strict';
import {extractTeamEvidence} from './extractTeamEvidence.mjs';
const results=[{team_id:'a',rider_id:'r1',rank:1,gap_seconds:0},{team_id:'b',rider_id:'r2',rider_name_snapshot:'PRIVATE'}];
const summary={output_snapshot:{universalResult:{roadCommandResolution:{riders:[{teamId:'a',riderId:'r1',phases:[{savedCommand:'attack',commandEffect:{performanceModifier:0,private:'PRIVATE'}}]},{teamId:'b',riderId:'r2',stageRole:'PRIVATE'},{teamId:'a',riderId:'r2',stageRole:'PRIVATE'}]},postStageUpdate:{riderUpdates:[{teamId:'a',riderId:'r1',finishEnergy:0},{teamId:'b',riderId:'r2',finishEnergy:99}]}}}};
test('team isolation and field allowlist',()=>{const r=extractTeamEvidence({teamId:'a',summary,results});assert.equal(r.results.length,1);assert.equal(r.commands.length,1);assert.equal(r.recovery.length,1);assert.ok(!JSON.stringify(r).includes('PRIVATE'));});
test('zero distinct from missing',()=>{const r=extractTeamEvidence({teamId:'a',summary,results});assert.equal(r.results[0].gap_seconds,0);assert.equal(r.results[0].elapsed_seconds,null);assert.equal(r.recovery[0].finishEnergy,0);assert.equal(r.commands[0].phases[0].effect.performanceModifier,0);});
test('historical missing data',()=>{const r=extractTeamEvidence({teamId:'a',results});assert.equal(r.coverage.commands,0);assert.equal(r.results.length,1);});
test('nonparticipant rejected',()=>assert.throws(()=>extractTeamEvidence({teamId:'c',summary,results}),/participation_required/));
test('deterministic and immutable',()=>{const before=JSON.stringify({summary,results});const a=extractTeamEvidence({teamId:'a',summary,results});assert.deepEqual(a,extractTeamEvidence({teamId:'a',summary,results}));assert.equal(JSON.stringify({summary,results}),before);});

test('phase evidence preserves false versus unknown and isolates riders',()=>{
 const s={output_snapshot:{universalResult:{riderSuitability:[{teamId:'a',riderId:'r1',suitabilityScore:0},{teamId:'b',riderId:'r2',suitabilityScore:99}],roadRaceResolution:{phase1Opening:{breakawayRiderIds:['r1','r2']},phase2Development:{successfulAttackRiderIds:['r2'],breakawayRiderIdsAtEnd:[]}}}}};
 const r=extractTeamEvidence({teamId:'a',summary:s,results});
 assert.equal(r.suitability.length,1);assert.equal(r.suitability[0].suitabilityScore,0);
 assert.equal(r.events.length,2);assert.equal(r.events[0].openingBreakaway,true);
 assert.equal(r.events[0].successfulAttack,null);assert.equal(r.events[1].successfulAttack,false);
 assert.equal(r.events[1].breakawayAtEnd,false);assert.ok(r.events.every(e=>e.riderId==='r1'));
});

test('incident evidence is private and distinguishes unknown from empty',()=>{
 const incidentRows=[{team_id:'a',rider_id:'r1',incident_type:'mechanical',time_loss_seconds:0,caused_dnf:false,metadata:{secret:'PRIVATE'},created_health_case_id:'PRIVATE'},{team_id:'b',rider_id:'r2',incident_type:'PRIVATE'},{team_id:'a',rider_id:'r2',incident_type:'PRIVATE'}];
 const r=extractTeamEvidence({teamId:'a',results,incidentRows});
 assert.equal(r.incidents.length,1);assert.equal(r.incidents[0].time_loss_seconds,0);assert.equal(r.incidents[0].caused_dnf,false);assert.ok(!JSON.stringify(r).includes('PRIVATE'));
 assert.equal(r.incidentEvidenceAvailable,true);
 assert.equal(extractTeamEvidence({teamId:'a',results,incidentRows:[]}).incidentEvidenceAvailable,true);
 assert.equal(extractTeamEvidence({teamId:'a',results}).incidentEvidenceAvailable,false);
});

test('attack and phase energy evidence excludes other teams and private fields',()=>{
 const s={output_snapshot:{universalResult:{roadRaceResolution:{phase2Development:{attackAttempts:[{teamId:'a',riderId:'r1',attackSucceeded:false,attackEnergyCost:0,deterministicOutcomeRoll:'PRIVATE'},{teamId:'b',riderId:'r2',attackSucceeded:true}],riderEnergy:[{teamId:'a',riderId:'r1',startEnergy:80,energyAfterPhase:0,supportWorkScore:0},{teamId:'b',riderId:'r2',startEnergy:99}]}}}}};
 const r=extractTeamEvidence({teamId:'a',summary:s,results});assert.equal(r.attackAttempts.length,1);assert.equal(r.attackAttempts[0].attackSucceeded,false);assert.equal(r.attackAttempts[0].attackEnergyCost,0);assert.equal(r.phaseEnergy.length,1);assert.equal(r.phaseEnergy[0].energyAfterPhase,0);assert.ok(!JSON.stringify(r).includes('PRIVATE'));
});
