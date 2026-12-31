import assert from 'node:assert/strict';
import pg from 'pg';
import {createReportCache} from './createReportCache.mjs';
import {processNextReportJob} from './processNextReportJob.mjs';
import {cleanupExpiredReports} from './cleanupExpiredReports.mjs';
import {enqueueAvailableReport} from './enqueueAvailableReport.mjs';
const pool=new pg.Pool({host:'127.0.0.1',port:55432,user:'postgres',database:'ppm_stage_report_test',password:process.env.PGPASSWORD,max:1});
const c=await pool.connect();
const query=(s,p=[])=>c.query(s,p);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const key={teamId:id(91),simulationRunId:id(92),raceId:id(93),stageId:id(94),reportVersion:1,retention:true};
try{
 assert.equal((await query('select current_database() as db')).rows[0].db,'ppm_stage_report_test');
 await query('begin');
 await query("set local statement_timeout='10s'");
 assert.equal((await query('select count(*)::int as n from public.race_stage_team_report_jobs')).rows[0].n,0);
 assert.equal((await query('select count(*)::int as n from public.race_stage_team_reports')).rows[0].n,0);
 await query('alter table public.race_stage_team_reports add column expires_game_at timestamp not null');
 await query('alter table public.race_stage_team_report_jobs add column expires_game_at timestamp not null');
 await query('create function public._get_current_game_clock_ts() returns timestamp language sql as $$ select current_setting(\'report_test.game_now\')::timestamp $$');
 await query("select set_config('report_test.game_now','2000-02-05 12:00:00',true)");
 await query('insert into public.clubs(id) values ($1)',[key.teamId]);
 await query("insert into public.race_stage_simulation_runs(id,status) values ($1,'completed')",[key.simulationRunId]);
 await query("insert into public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at) values ($1,$2,$3,$4,1,'2000-02-11 12:00:00')",[key.raceId,key.stageId,key.teamId,key.simulationRunId]);
 const cache=createReportCache(query);
 const withTransaction=fn=>fn({query,cache});
 const worker=()=>processNextReportJob({withTransaction,canRun:async()=>true,retention:true,generate:async()=>({teamId:key.teamId,reportVersion:1})});
 assert.equal((await worker()).outcome,'generated');
 assert.ok(await cache.get(key));
 assert.equal((await query('select expires_game_at::text as expiry from public.race_stage_team_reports')).rows[0].expiry,'2000-02-11 12:00:00');
 console.log('PASS: report generated with original expiry and readable before deadline');
 await query("update public.race_stage_team_report_jobs set status='pending'");
 await query("select set_config('report_test.game_now','2000-02-11 12:00:00',true)");
 assert.equal(await cache.get(key),null);
 assert.equal((await worker()).status,'idle');
 console.log('PASS: expired report hidden and expired job skipped');
 const cleanup=await cleanupExpiredReports({withTransaction,canRun:async()=>true});
 assert.deepEqual(cleanup,{status:'completed',reports:1,jobs:1});
 assert.equal((await query('select count(*)::int as n from public.race_stage_simulation_runs where id=$1',[key.simulationRunId])).rows[0].n,1);
 console.log('PASS: cleanup removed report and job but preserved source run');
 assert.equal((await enqueueAvailableReport({key,query:()=>assert.fail('expired request reached SQL'),loadPublicationClock:async()=>({completedGameAt:'2000-02-01T12:00:00Z',nowGameAt:'2000-02-11T12:00:00Z'})})).status,'unavailable');
 console.log('PASS: expired report cannot be requeued through admission adapter');
}finally{
 try{await query('rollback');}finally{c.release();await pool.end();}
}
