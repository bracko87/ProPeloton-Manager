import test from 'node:test';
import assert from 'node:assert/strict';
import {createReportTransaction} from './createReportTransaction.mjs';
function fixture(failRollback=false){
 const calls=[];const releases=[];
 const client={query:async(sql,params)=>{calls.push([sql,params]);if(failRollback&&sql==='ROLLBACK')throw Error('rollback');return {rows:[]};},release:discard=>releases.push(discard)};
 return {calls,releases,tx:createReportTransaction({connect:async()=>client})};
}
test('successful work commits on same connection',async()=>{const f=fixture();assert.equal(await f.tx(async({query,cache})=>{assert.equal(typeof cache.get,'function');await query('select $1',[1]);return 7;}),7);assert.match(f.calls[0][0],/^BEGIN/);assert.equal(f.calls.at(-1)[0],'COMMIT');assert.deepEqual(f.releases,[false]);});
test('failed work rolls back and releases connection',async()=>{const f=fixture();await assert.rejects(f.tx(async()=>{throw Error('work');}),/work/);assert.equal(f.calls.at(-1)[0],'ROLLBACK');assert.deepEqual(f.releases,[false]);});
test('failed rollback discards connection',async()=>{const f=fixture(true);await assert.rejects(f.tx(async()=>{throw Error('work');}),/work/);assert.deepEqual(f.releases,[true]);});
test('transaction timeouts are configured before work',async()=>{const f=fixture();await f.tx(async()=>{assert.equal(f.calls.length,4);assert.match(f.calls[1][0],/statement_timeout/);assert.match(f.calls[2][0],/lock_timeout/);assert.match(f.calls[3][0],/idle_in_transaction_session_timeout/);});});
