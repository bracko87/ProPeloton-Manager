import test from 'node:test';
import assert from 'node:assert/strict';
import {createWorkloadGate} from './createWorkloadGate.mjs';
test('terminal runs allow report work',async()=>assert.equal(await createWorkloadGate(async(sql)=>{assert.match(sql,/status not in/);return {rows:[{allowed:true}]};})(),true));
test('active or unknown run defers report work',async()=>assert.equal(await createWorkloadGate(async()=>({rows:[{allowed:false}]}))(),false));
test('missing or malformed workload response fails closed',async()=>{for(const rows of [[],[{allowed:'true'}]])assert.equal(await createWorkloadGate(async()=>({rows}))(),false);});
test('database error defers report work',async()=>assert.equal(await createWorkloadGate(async()=>{throw Error('unavailable');})(),false));
