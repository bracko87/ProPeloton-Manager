import test from 'node:test';
import assert from 'node:assert/strict';
import {analyzeRaceObjectives} from './analyzeRaceObjectives.mjs';
const commands=[{riderId:'r1',phases:[{phaseNumber:1,resolvedCommand:'control_tempo',effect:{performanceModifier:0,roleAdjustedEffortMultiplier:1.18}}]}];
test('breakaway evidence and modeled modifiers remain separate observations',()=>{
 const [r]=analyzeRaceObjectives({commands,events:[{riderId:'r1',phaseNumber:1,openingBreakaway:true,successfulAttack:false}]});
 assert.deepEqual(r.observations,[{code:'openingBreakaway',value:true},{code:'successfulAttack',value:false},{code:'performanceModifier',value:0},{code:'roleAdjustedEffortMultiplier',value:1.18}]);
});
test('other riders and phases cannot establish breakaway evidence',()=>{
 const [r]=analyzeRaceObjectives({commands,events:[{riderId:'r2',phaseNumber:1,openingBreakaway:true},{riderId:'r1',phaseNumber:2,openingBreakaway:true}]});
 assert.equal(r.observations.length,2);
});
test('unknown outcome and missing modifier are omitted',()=>{
 const [r]=analyzeRaceObjectives({commands:[{riderId:'r1',phases:[{phaseNumber:1}]}],events:[{riderId:'r1',phaseNumber:1,openingBreakaway:null}]});
 assert.deepEqual(r.observations,[]);
});
