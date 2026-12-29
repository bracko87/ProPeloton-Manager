import test from 'node:test';
import assert from 'node:assert/strict';
import {evaluateTactics} from './evaluateTactics.mjs';
const evaluate=(event,eligible=true,command='attack')=>evaluateTactics({commands:[{riderId:'r1',eligibleToStart:eligible,phases:[{phaseNumber:3,savedCommand:command,resolvedCommand:command}]}],events:event?[event]:[]})[0];
test('recorded successful attack is effective',()=>assert.equal(evaluate({riderId:'r1',phaseNumber:3,successfulAttack:true}).status,'effective'));
test('negative success alone is not proof of failed execution',()=>assert.equal(evaluate({riderId:'r1',phaseNumber:3,successfulAttack:false}).status,'not_assessable'));
test('missing evidence remains unknown',()=>assert.equal(evaluate(null).status,'not_assessable'));
test('ineligible rider did not execute command',()=>assert.equal(evaluate(null,false).status,'not_executed'));
test('other rider or phase cannot support assessment',()=>{assert.equal(evaluate({riderId:'r2',phaseNumber:3,successfulAttack:true}).status,'not_assessable');assert.equal(evaluate({riderId:'r1',phaseNumber:2,successfulAttack:true}).status,'not_assessable');});
test('unrelated command not rated from attack outcome',()=>assert.equal(evaluate({riderId:'r1',phaseNumber:3,successfulAttack:true},true,'control_tempo').status,'not_assessable'));

test('explicit attack outcomes distinguish failure and mixed results',()=>{
 const run=outcomes=>evaluateTactics({commands:[{riderId:'r1',phases:[{phaseNumber:3,resolvedCommand:'attack'}]}],attackAttempts:outcomes.map(attackSucceeded=>({riderId:'r1',phaseNumber:3,attackSucceeded}))})[0].status;
 assert.equal(run([false]),'ineffective');assert.equal(run([true,false]),'partially_effective');assert.equal(run([true]),'effective');assert.equal(run([null]),'not_assessable');
});
