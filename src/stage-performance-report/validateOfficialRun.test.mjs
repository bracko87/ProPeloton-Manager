import test from 'node:test';
import assert from 'node:assert/strict';
import {validateOfficialRun} from './validateOfficialRun.mjs';
const input={stageId:'s',raceId:'r',run:{id:'x',stage_id:'s',race_id:'r',status:'completed',result_summary_json:{results_published:true,verification_only:false,official_outputs_persisted:true}},results:[{simulation_run_id:'x',stage_id:'s',race_id:'r'}]};
test('published completed run accepted',()=>assert.equal(validateOfficialRun(input),true));
test('failed or unrelated run rejected',()=>{for(const patch of [{status:'failed'},{stage_id:'other'}])assert.throws(()=>validateOfficialRun({...input,run:{...input.run,...patch}}),/official_run_required/);});
test('verification and unpublished runs rejected',()=>{for(const patch of [{verification_only:true},{results_published:false},{official_outputs_persisted:null}])assert.throws(()=>validateOfficialRun({...input,run:{...input.run,result_summary_json:{...input.run.result_summary_json,...patch}}}),/published_run_required/);});
test('mixed run or missing results rejected',()=>{for(const results of [[],[...input.results,{...input.results[0],simulation_run_id:'other'}]])assert.throws(()=>validateOfficialRun({...input,results}),/result_run_mismatch/);});

const publication={stage_id:'s',calculation_run_id:'x',calculation_status:'done',completion_status:'done',results_published:true,results_published_at_real:'2026-12-29T22:19:08Z'};
test('official operational publication overrides stale snapshot flags',()=>assert.equal(validateOfficialRun({...input,publication,run:{...input.run,result_summary_json:{verification_only:false,results_published:false,official_outputs_persisted:false}}}),true));
test('operational status fails closed on mismatch or missing publication',()=>{for(const patch of [{stage_id:'other'},{calculation_run_id:'other'},{calculation_status:'running'},{completion_status:'pending'},{results_published:false},{results_published_at_real:null}])assert.throws(()=>validateOfficialRun({...input,publication:{...publication,...patch}}),/published_run_required/);assert.throws(()=>validateOfficialRun({...input,publication:null}),/published_run_required/);});
test('verification-only remains rejected even with operational publication',()=>assert.throws(()=>validateOfficialRun({...input,publication,run:{...input.run,result_summary_json:{verification_only:true}}}),/published_run_required/));
