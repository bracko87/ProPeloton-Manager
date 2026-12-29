import test from 'node:test';
import assert from 'node:assert/strict';
import {analyzePhaseEnergy} from './analyzePhaseEnergy.mjs';
test('energy and support observations retain measured values',()=>{
 const [r]=analyzePhaseEnergy({phaseEnergy:[{riderId:'r1',phaseNumber:2,startEnergy:80,energyAfterPhase:60,objectiveEnergyCost:4,baselinePhaseEnergyCost:15,totalPhaseEnergyCost:20,supportWorkScore:3,protectionReceivedScore:0}]});
 assert.deepEqual(r.observations.map(o=>o.value),[20,4,5,3,0]);
 assert.equal(r.riderId,'r1');assert.equal(r.phaseNumber,2);
});
test('missing evidence does not become zero',()=>{
 const [r]=analyzePhaseEnergy({phaseEnergy:[{riderId:'r1',startEnergy:80,energyAfterPhase:null,supportWorkScore:null}]});
 assert.deepEqual(r.observations,[]);assert.deepEqual(analyzePhaseEnergy({}),[]);
});
test('negative baseline difference is preserved without causal claim',()=>{
 const [r]=analyzePhaseEnergy({phaseEnergy:[{baselinePhaseEnergyCost:20,totalPhaseEnergyCost:15}]});
 assert.deepEqual(r.observations,[{code:'cost_above_baseline',value:-5}]);
});
