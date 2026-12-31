import test from 'node:test';
import assert from 'node:assert/strict';
import {processNextReportJob} from './processNextReportJob.mjs';
import {createReportCache} from './createReportCache.mjs';
import {enqueueAvailableReport} from './enqueueAvailableReport.mjs';
const key={raceId:'r',stageId:'s',teamId:'t',simulationRunId:'x',reportVersion:1,retention:true};
test('retention worker excludes expired pending jobs',async()=>{
 let calls=0;
 const result=await processNextReportJob({retention:true,canRun:async()=>true,generate:()=>assert.fail(),withTransaction:fn=>fn({query:async sql=>{if(++calls===1)return {rows:[{acquired:true}]};assert.match(sql,/expires_game_at > public\._get_current_game_clock_ts/);return {rows:[]};}})});
 assert.equal(result.status,'idle');
});
test('retention cache reads only unexpired report',async()=>{
 const cache=createReportCache(async(sql,p)=>{assert.match(sql,/expires_game_at > public\._get_current_game_clock_ts/);assert.deepEqual(p,['r','s','t','x',1]);return {rows:[]};});
 assert.equal(await cache.get(key),null);
});
test('retention cache copies expiry from eligible pending job',async()=>{
 const report={teamId:'t',reportVersion:1};
 const cache=createReportCache(async(sql,p)=>{assert.match(sql,/j\.expires_game_at/);assert.match(sql,/j\.status='pending'/);assert.match(sql,/j\.expires_game_at > public\._get_current_game_clock_ts/);assert.deepEqual(p,['r','s','t','x',1,JSON.stringify(report)]);return {rows:[{report_data:report}]};});
 assert.deepEqual(await cache.put(key,report),report);
});
test('expired publication cannot enqueue a report',async()=>{
 const result=await enqueueAvailableReport({key,query:()=>assert.fail(),loadPublicationClock:async()=>({completedGameAt:'2000-02-01T00:00:00Z',nowGameAt:'2000-02-11T00:00:00Z'})});
 assert.equal(result.status,'unavailable');
});
test('queue admission binds original expiry and rechecks game clock',async()=>{
 const result=await enqueueAvailableReport({key,loadPublicationClock:async()=>({completedGameAt:'2000-02-01T00:00:00Z',nowGameAt:'2000-02-05T00:00:00Z'}),query:async(sql,p)=>{assert.equal(p[5],'2000-02-11T00:00:00.000');assert.match(sql,/public\._get_current_game_clock_ts/);assert.match(sql,/on conflict/);return {rows:[{id:'job'}]};}});
 assert.equal(result.status,'queued');
});
