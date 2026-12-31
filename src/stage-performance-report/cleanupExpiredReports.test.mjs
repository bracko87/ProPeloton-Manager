import test from 'node:test';
import assert from 'node:assert/strict';
import {cleanupExpiredReports} from './cleanupExpiredReports.mjs';
test('cleanup uses game clock and bounded deletes only on report tables',async()=>{
 const calls=[];const responses=[{rows:[{acquired:true}]},{rows:[{game_now:'2000-03-06 12:00:00'}]},{rowCount:3},{rowCount:4}];
 const result=await cleanupExpiredReports({canRun:async()=>true,withTransaction:async fn=>fn({query:async(sql,p)=>{calls.push({sql,p});return responses.shift();}})});
 assert.deepEqual(result,{status:'completed',reports:3,jobs:4});
 assert.match(calls[1].sql,/_get_current_game_clock_ts/);
 for(const call of calls.slice(2)){assert.deepEqual(call.p,['2000-03-06 12:00:00',100]);assert.match(call.sql,/expires_game_at <=/);assert.match(call.sql,/limit \$2/);assert.match(call.sql,/delete from public\.race_stage_team_report/);}
});
test('busy workload skips cleanup transaction',async()=>assert.deepEqual(await cleanupExpiredReports({canRun:async()=>false,withTransaction:()=>assert.fail()}),{status:'deferred'}));
test('contended worker lock prevents deletion',async()=>assert.deepEqual(await cleanupExpiredReports({canRun:async()=>true,withTransaction:fn=>fn({query:async()=>({rows:[{acquired:false}]})})}),{status:'busy'}));
test('missing game clock prevents deletion',async()=>{let calls=0;assert.deepEqual(await cleanupExpiredReports({canRun:async()=>true,withTransaction:fn=>fn({query:async()=>++calls===1?{rows:[{acquired:true}]}:{rows:[{game_now:null}]}})}),{status:'deferred'});assert.equal(calls,2);});
test('invalid cleanup limit rejected',async()=>assert.rejects(cleanupExpiredReports({limit:101}),/invalid_cleanup_limit/));
