import test from 'node:test';
import assert from 'node:assert/strict';
import {processNextReportJob} from './processNextReportJob.mjs';
const job={id:'j',race_id:'r',stage_id:'s',team_id:'t',simulation_run_id:'x',report_version:1,attempts:0};
function fixture({row=job,acquired=true,existing=null,fail=false}={}){
 const calls=[];
 const query=async(sql,p)=>{calls.push([sql,p]);return {rows:sql.includes('pg_try')?[{acquired}]:sql.startsWith('select *')?(row?[row]:[]):[]};};
 return {calls,args:{canRun:async()=>true,now:()=>0,withTransaction:async fn=>fn({query,cache:{get:async()=>existing,put:async()=>{if(fail)throw Error('write');}}}),generate:async()=>({teamId:'t',reportVersion:1})}};
}
test('idle queue does not generate',async()=>{const f=fixture({row:null});assert.equal((await processNextReportJob(f.args)).status,'idle');});
test('contended worker does not claim job',async()=>{const f=fixture({acquired:false});assert.equal((await processNextReportJob(f.args)).status,'busy');assert.equal(f.calls.length,1);});
test('successful job is completed',async()=>{const f=fixture();assert.equal((await processNextReportJob(f.args)).outcome,'generated');assert.equal(f.calls.at(-1)[1][1],'completed');});
test('cached job skips generation',async()=>{const f=fixture({existing:{}});assert.equal((await processNextReportJob({...f.args,generate:async()=>assert.fail()})).outcome,'cached');});
test('failed write rolls back savepoint and records retry',async()=>{const f=fixture({fail:true});assert.equal((await processNextReportJob(f.args)).status,'pending');assert.ok(f.calls.some(([s])=>s.startsWith('rollback to')));assert.equal(f.calls.at(-1)[1][2],1);});
test('third failure marks job failed',async()=>{const f=fixture({fail:true,row:{...job,attempts:2}});assert.equal((await processNextReportJob(f.args)).status,'failed');});
