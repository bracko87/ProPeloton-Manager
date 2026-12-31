import test from 'node:test';
import assert from 'node:assert/strict';
import {jobRetryPolicy as policy} from './jobRetryPolicy.mjs';
test('failure retries after five minutes',()=>assert.deepEqual(policy({attempts:0,outcome:'error',nowMs:0}),{status:'pending',attempts:1,nextAttemptAt:'1970-01-01T00:05:00.000Z'}));
test('third failure is terminal',()=>assert.equal(policy({attempts:2,outcome:'error',nowMs:0}).status,'failed'));
test('workload deferrals do not consume retries',()=>{for(const outcome of ['busy','deferred'])assert.equal(policy({attempts:2,outcome,nowMs:0}).attempts,2);});
test('successful or cached reports complete job',()=>{for(const outcome of ['generated','cached'])assert.equal(policy({attempts:2,outcome,nowMs:0}).status,'completed');});
test('invalid states and outcomes rejected',()=>{assert.throws(()=>policy({attempts:3,outcome:'error',nowMs:0}));assert.throws(()=>policy({attempts:0,outcome:'unknown',nowMs:0}));});
