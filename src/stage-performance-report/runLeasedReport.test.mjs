import test from 'node:test';
import assert from 'node:assert/strict';
import {runLeasedReport} from './runLeasedReport.mjs';
test('optimization refuses claim without loading evidence',async()=>{
 const calls=[];const out=await runLeasedReport(async(name)=>{calls.push(name);return {status:'deferred'}});
 assert.deepEqual(out,{status:'deferred'});assert.deepEqual(calls,['claim_stage_report_job_v1']);
});
test('optimization gate during evidence releases lease without failure',async()=>{
 const calls=[];const out=await runLeasedReport(async(name,args)=>{
 calls.push(name);
 if(name==='claim_stage_report_job_v1')return {status:'claimed',job:{id:'j',lease_token:'t'}};
 if(name==='load_stage_report_evidence_v1')return {status:'deferred'};
 assert.equal(name,'defer_stage_report_job_v1');assert.deepEqual(args,{p_job_id:'j',p_token:'t'});return {status:'deferred'};
 });
 assert.deepEqual(out,{status:'deferred'});assert.deepEqual(calls,['claim_stage_report_job_v1','load_stage_report_evidence_v1','defer_stage_report_job_v1']);
});
test('invalid evidence follows failure path, not optimization deferral',async()=>{
 const calls=[];const out=await runLeasedReport(async(name,args)=>{
 calls.push(name);if(name==='claim_stage_report_job_v1')return {status:'claimed',job:{id:'j',lease_token:'t'}};
 if(name==='load_stage_report_evidence_v1')return {status:'unavailable'};
 assert.equal(name,'finish_stage_report_job_v1');assert.equal(args.p_report,null);return {status:'retry'};
 });
 assert.deepEqual(out,{status:'retry'});assert.equal(calls.length,3);
});
