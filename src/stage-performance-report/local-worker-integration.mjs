import assert from 'node:assert/strict';
import pg from 'pg';
import {createReportTransaction} from './createReportTransaction.mjs';
import {processNextReportJob} from './processNextReportJob.mjs';
import {validateOfficialRun} from './validateOfficialRun.mjs';
import {buildTeamReport} from './buildTeamReport.mjs';
const pool=new pg.Pool({host:'127.0.0.1',port:55432,user:'postgres',database:'ppm_stage_report_test',password:process.env.PGPASSWORD,max:2});
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const team=id(81),opponent=id(82),runId=id(83),raceId=id(84),stageId=id(85),jobId=id(86);
let seeded=false;
try{
 const db=await pool.query('select current_database() as db');
 assert.equal(db.rows[0].db,'ppm_stage_report_test');
 const tx=createReportTransaction(pool);
 await tx(async({query})=>{
 assert.equal((await query('select count(*)::int as n from public.race_stage_team_report_jobs')).rows[0].n,0,'test queue must be empty');
 await query('insert into public.clubs(id) values ($1),($2)',[team,opponent]);
 await query("insert into public.race_stage_simulation_runs(id,status) values ($1,'completed')",[runId]);
 await query('insert into public.race_stage_team_report_jobs(id,race_id,stage_id,team_id,simulation_run_id,report_version) values ($1,$2,$3,$4,$5,1)',[jobId,raceId,stageId,team,runId]);
 });
 seeded=true;
 const summary={results_published:true,verification_only:false,official_outputs_persisted:true,engineKey:'synthetic_test',engineVersion:'1',output_snapshot:{universalResult:{postStageUpdate:{riderUpdates:[{teamId:team,riderId:id(87),startEnergy:100,finishEnergy:40},{teamId:opponent,riderId:id(88),startEnergy:99,finishEnergy:1}]}}}};
 const results=[{team_id:team,rider_id:id(87),rider_name_snapshot:'Own rider',rank:1},{team_id:opponent,rider_id:id(88),rider_name_snapshot:'PRIVATE_OPPONENT',rank:2}].map(r=>({...r,race_id:raceId,stage_id:stageId,simulation_run_id:runId}));
 let calls=0;
 const generate=async({key})=>{
 calls++;
 assert.equal(key.teamId,team);
 validateOfficialRun({run:{id:runId,race_id:raceId,stage_id:stageId,status:'completed',result_summary_json:summary},results,raceId,stageId});
 return buildTeamReport({teamId:team,summary,results,incidentRows:[]});
 };
 const worker=()=>processNextReportJob({withTransaction:tx,canRun:async()=>true,generate});
 const first=await worker();
 assert.equal(first.status,'completed');assert.equal(first.outcome,'generated');
 const saved=await pool.query('select report_data from public.race_stage_team_reports where team_id=$1',[team]);
 assert.equal(saved.rows.length,1);
 const report=saved.rows[0].report_data;
 assert.equal(report.results.length,1);assert.equal(report.recovery.length,1);
 assert.equal(report.results[0].rider_id,id(87));
 assert.equal(report.recovery[0].riderId,id(87));
 assert.ok(!JSON.stringify(report).includes(id(88)));
 assert.ok(!JSON.stringify(report).includes('PRIVATE_OPPONENT'));
 console.log('PASS: worker generated and stored own-team report without opponent data');
 await pool.query("update public.race_stage_team_report_jobs set status='pending' where id=$1",[jobId]);
 const second=await worker();assert.equal(second.outcome,'cached');assert.equal(calls,1);
 assert.equal((await pool.query('select count(*)::int as n from public.race_stage_team_reports where team_id=$1',[team])).rows[0].n,1);
 console.log('PASS: repeated job reused cached report');
 assert.equal((await worker()).status,'idle');
 console.log('PASS: completed job no longer selected');
}finally{
 try{if(seeded)await createReportTransaction(pool)(async({query})=>{
 await query('delete from public.race_stage_team_reports where team_id=$1 and simulation_run_id=$2',[team,runId]);
 await query('delete from public.race_stage_team_report_jobs where id=$1',[jobId]);
 await query('delete from public.race_stage_simulation_runs where id=$1',[runId]);
 await query('delete from public.clubs where id in ($1,$2)',[team,opponent]);
 });}finally{await pool.end();}
}
