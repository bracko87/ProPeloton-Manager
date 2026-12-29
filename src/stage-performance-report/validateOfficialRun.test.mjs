import test from 'node:test';
import assert from 'node:assert/strict';
import {validateOfficialRun} from './validateOfficialRun.mjs';
const input={stageId:'s',raceId:'r',run:{id:'x',stage_id:'s',race_id:'r',status:'completed',result_summary_json:{results_published:true,verification_only:false,official_outputs_persisted:true}},results:[{simulation_run_id:'x',stage_id:'s',race_id:'r'}]};
test('published completed run accepted',()=>assert.equal(validateOfficialRun(input),true));
test('failed or unrelated run rejected',()=>{for(const patch of [{status:'failed'},{stage_id:'other'}])assert.throws(()=>validateOfficialRun({...input,run:{...input.run,...patch}}),/official_run_required/);});
test('verification and unpublished runs rejected',()=>{for(const patch of [{verification_only:true},{results_published:false},{official_outputs_persisted:null}])assert.throws(()=>validateOfficialRun({...input,run:{...input.run,result_summary_json:{...input.run.result_summary_json,...patch}}}),/published_run_required/);});
test('mixed run or missing results rejected',()=>{for(const results of [[],[...input.results,{...input.results[0],simulation_run_id:'other'}]])assert.throws(()=>validateOfficialRun({...input,results}),/result_run_mismatch/);});
