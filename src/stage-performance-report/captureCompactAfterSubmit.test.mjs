import test from 'node:test';
import assert from 'node:assert/strict';
import {prepareCommittedCapture,captureCompactAfterSubmit,CAPTURE_TEAM} from './captureCompactAfterSubmit.mjs';
import {performance} from 'node:perf_hooks';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const stageId=id(1),runId=id(2),raceId=id(3),other=id(4),ownIds=Array.from({length:8},(_,i)=>id(10+i));
const roster=Array.from({length:200},(_,i)=>({riderId:i<8?ownIds[i]:id(100+i),teamId:i<8?CAPTURE_TEAM:other}));
const phases=[1,2,3,4].map(phaseNumber=>({phaseNumber,phaseKey:'phase'+phaseNumber,savedCommand:'attack',resolvedCommand:'attack',commandEffect:{performanceModifier:2}}));
const phase={successfulAttackRiderIds:[ownIds[0]],breakawayRiderIds:[ownIds[0]],attackAttempts:roster.map(r=>({...r,attemptKm:30,attackSucceeded:r.riderId===ownIds[0]})),riderEnergy:roster.map(r=>({...r,startEnergy:100,energyAfterPhase:90}))};
const u={validationPassed:true,roadCommandResolution:{riders:roster.map(r=>({...r,phases,stageRole:'sprinter'}))},postStageUpdate:{riderUpdates:roster.map(r=>({...r,startEnergy:100,finishEnergy:56,estimatedDaysToFullRecovery:2}))},phase9Modifiers:{teams:[{teamId:CAPTURE_TEAM,sources:{staffSupportPoints:3,supplyEnergySavingPct:2,equipmentPerformanceBonusPoints:4}}]},roadRaceResolution:{phase1Opening:phase,phase2Development:phase,phase3Decisive:phase,phase4Finish:phase}};
Object.defineProperty(u,'replayTimeline',{get(){throw Error('replay must not be accessed');}});
const output={raceId,stageId,contractVersion:'universal_race_stage_output_v1',engineKey:'ppm_universal_race_v1',engineVersion:'1',applicationManifest:{readyForApplication:true},publication:{stageResults:roster},universalResult:u};
const receipt={status:'calculated_hidden',stage_id:stageId,simulation_run_id:runId,race_id:raceId,phase11_manifest_ready:true,results_published:false,official_outputs_persisted:false,output_hash_md5:'a'.repeat(32)};
const args={stageId,runId,output,receipt};
test('official receipt produces only own compact sections; replay never accessed',()=>{
 const p=prepareCommittedCapture(args);assert.equal(p.p_sections.participantIds.length,8);assert.equal(p.p_sections.tactics.length,32);assert.equal(p.p_sections.recovery[0].estimatedDaysToFullRecovery,2);assert.equal(p.p_sections.resources[0].equipmentPerformanceBonusPoints,4);
 assert.doesNotMatch(JSON.stringify(p),new RegExp(other));assert.equal(p.p_sections.results,undefined);
 assert.ok(new TextEncoder().encode(JSON.stringify(p.p_sections)).byteLength<60000);
});
test('disabled, unrelated stage, rejected/stale receipt, oversize, no evidence, failure all fail open',async()=>{
 let sends=0;const send=async()=>{sends++;return true;};
 assert.equal(await captureCompactAfterSubmit({...args,enabled:false,send}), 'disabled');
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,receipt:{...receipt,status:'stale_lease'},send}),'skipped');
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,output:{...output,publication:{stageResults:roster.slice(8)}},send}),'skipped');
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,output:{...output,publication:{stageResults:Array(513).fill(roster[0])}},send}),'skipped');
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,output:{...output,universalResult:{validationPassed:true}},send}),'skipped');
 assert.equal(sends,0);assert.equal(await captureCompactAfterSubmit({...args,enabled:true,send}), 'captured');assert.equal(sends,1);
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,send:async()=>{throw Error('network');}}),'skipped');
 assert.equal(await captureCompactAfterSubmit({...args,enabled:true,send:async()=>false}),'deferred');
});
test('200-rider, four-phase capture benchmark (projection only, not worker/DB latency)',()=>{
 const samples=[];let bytes;
 for(let i=0;i<110;i++){const t=performance.now();const p=prepareCommittedCapture(args);const elapsed=performance.now()-t;bytes=new TextEncoder().encode(JSON.stringify(p.p_sections)).byteLength;if(i>=10)samples.push(elapsed);}
 samples.sort((a,b)=>a-b);console.log(JSON.stringify({fixtureRiders:200,ownRiders:8,iterations:100,p50Ms:samples[49],p95Ms:samples[94],maxMs:samples.at(-1),bytes}));
 assert.ok(samples[94]<50,'local p95 budget 50ms');
});
test('worker adapter makes at most one abortable RPC only when enabled',async()=>{
 const {captureWorkerStageReport}=await import('./captureWorkerHook.mjs');
 let calls=0;
 const client={rpc(name,p){calls++;assert.equal(name,'capture_stage_report_sections_v1');assert.equal(p.p_output_hash,receipt.output_hash_md5);return {abortSignal(signal){assert.ok(signal instanceof AbortSignal);return Promise.resolve({data:true,error:null});}};}};
 assert.equal(await captureWorkerStageReport(client,stageId,runId,output,receipt,()=>undefined),'disabled');assert.equal(calls,0);
 assert.equal(await captureWorkerStageReport(client,stageId,runId,output,receipt,()=>{throw Error('env denied');}),'skipped');assert.equal(calls,0);
 assert.equal(await captureWorkerStageReport(client,stageId,runId,output,receipt,()=>'1'),'captured');assert.equal(calls,1);
 assert.equal(await captureWorkerStageReport({rpc(){throw Error('offline');}},stageId,runId,output,receipt,()=>'1'),'skipped');
});
