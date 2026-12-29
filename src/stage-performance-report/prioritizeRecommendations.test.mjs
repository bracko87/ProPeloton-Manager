import test from 'node:test';
import assert from 'node:assert/strict';
import {prioritizeRecommendations} from './prioritizeRecommendations.mjs';
test('groups repeated recommendations without losing phase evidence',()=>{
 const a={code:'review_effort_if_conserving_energy',riderId:'r1',phaseNumber:1,evidence:{extraCost:3}};
 const r=prioritizeRecommendations([a,a,{...a,phaseNumber:2}]);
 assert.equal(r.length,1);assert.equal(r[0].evidence.length,2);
});
test('preparation and recovery precede optional tactical reviews',()=>{
 const r=prioritizeRecommendations([{code:'review_effort_if_conserving_energy'},{code:'review_recovery_before_next_race'},{code:'review_resource_shortages'}]);
 assert.deepEqual(r.map(x=>x.priority),[1,2,4]);
});
test('different riders remain separate and unknown codes are ignored',()=>{
 const r=prioritizeRecommendations([{code:'review_failed_attack_timing',riderId:'a'},{code:'review_failed_attack_timing',riderId:'b'},{code:'unknown'}]);
 assert.deepEqual(r.map(x=>x.riderId),['a','b']);assert.deepEqual(prioritizeRecommendations(null),[]);
});
