import test from 'node:test';import assert from 'node:assert/strict';import {submitWithReceipt as submit} from './submit-with-receipt.mjs';
const a={p_stage_id:'s',p_simulation_run_id:'r',p_lease_token:'l'};
const receipt={status:'calculated_hidden',stage_id:'s',simulation_run_id:'r',phase11_manifest_ready:true,results_published:false,official_outputs_persisted:false,input_hash_md5:'a'.repeat(32),output_hash_md5:'b'.repeat(32)};
test('lost committed response, exact receipt and no duplicate submit',async()=>{let calls=0;assert.equal(await submit(async()=>{calls++;if(calls===1)throw Error('HTTP 520');return receipt},a),receipt);assert.equal(calls,2)});
test('missing receipt cannot advance',async()=>{await assert.rejects(submit(async(n)=>{if(n.includes('submit_chunked'))throw Error('HTTP 520');return {status:'receipt_not_found'}},a),/520/)});
test('wrong run receipt cannot advance',async()=>{await assert.rejects(submit(async(n)=>{if(n.includes('submit_chunked'))throw Error('HTTP 520');return {...receipt,simulation_run_id:'wrong'}},a),/520/)});
test('deterministic error does not query receipt',async()=>{let calls=0;await assert.rejects(submit(async()=>{calls++;throw Error('invalid manifest')},a),/invalid manifest/);assert.equal(calls,1)});
