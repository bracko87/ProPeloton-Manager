import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import pg from 'pg';
const pool=new pg.Pool({host:'127.0.0.1',port:55432,user:'postgres',database:'ppm_stage_report_test',password:process.env.PGPASSWORD,max:1});
const c=await pool.connect();
const q=(s,p=[])=>c.query(s,p);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const team=id(101),run=id(102),race=id(103),stage=id(104),user=id(105);
const load=name=>readFileSync(new URL('./sql/'+name,import.meta.url),'utf8').replace(/^BEGIN;\s*$/m,'').replace(/^COMMIT;\s*$/m,'');
try{
 assert.equal((await q('select current_database() as db')).rows[0].db,'ppm_stage_report_test');
 await q('begin');
 await q("set local statement_timeout='10s'");
 for(const name of ['retention-review.sql','lease-review.sql'])await q(load(name));
 await q(`create schema ppm_global_background_private;
 create function ppm_global_background_private.background_allowed() returns boolean language sql as $$select true$$;
 create function public._get_current_game_clock_ts() returns timestamp language sql as $$select timestamp '2000-02-05 12:00:00'$$;
 create schema auth;
 create table auth.users(id uuid primary key,is_anonymous boolean);
 alter table public.clubs add column owner_user_id uuid,add column deleted_at timestamptz,add column is_ai boolean;
 create table public.race_operations_stage_status_v1(stage_id uuid,race_id uuid,calculation_run_id uuid,results_published boolean,completion_status text,calculation_status text,is_cancelled boolean);
 create table public.race_stage_results(stage_id uuid,race_id uuid,team_id uuid,simulation_run_id uuid);`);
 for(const name of ['lease-claim-review.sql','lease-completion-review.sql'])await q(load(name));
 for(const role of ['anon','authenticated','service_role']){
 const {rows}=await q("select has_function_privilege($1,'public.claim_stage_report_job_v1()','EXECUTE') as claim,has_function_privilege($1,'public.finish_stage_report_job_v1(uuid,uuid,jsonb)','EXECUTE') as finish",[role]);
 assert.equal(rows[0].claim,role==='service_role');
 assert.equal(rows[0].finish,role==='service_role');
 }
 console.log('PASS: worker RPC execution grants restricted to service role among API roles');
 const other=await new pg.Client({host:'127.0.0.1',port:55432,user:'postgres',database:'ppm_stage_report_test',password:process.env.PGPASSWORD});
 await other.connect();
 try{
 await q("select pg_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0))");
 await other.query('begin');
 const result=await other.query("select pg_try_advisory_xact_lock(hashtextextended('ppm-stage-report-worker-v1',0)) as acquired");
 assert.equal(result.rows[0].acquired,false);
 await other.query('rollback');
 console.log('PASS: independent connection cannot acquire worker transaction lock');
 }finally{await other.end();}
 await q('insert into auth.users values($1,false)',[user]);
 await q('insert into public.clubs(id,owner_user_id,is_ai) values($1,$2,false)',[team,user]);
 await q("insert into public.race_stage_simulation_runs values($1,'completed')",[run]);
 await q("insert into public.race_operations_stage_status_v1 values($1,$2,$3,true,'done','done',false)",[stage,race,run]);
 await q('insert into public.race_stage_results values($1,$2,$3,$4)',[stage,race,team,run]);
 await q("insert into public.race_stage_team_report_jobs(race_id,stage_id,team_id,simulation_run_id,report_version,expires_game_at) values($1,$2,$3,$4,1,'2000-02-11')",[race,stage,team,run]);
 const claim=async()=> (await q('select public.claim_stage_report_job_v1() as v')).rows[0].v;
 const finish=async(j,report)=>(await q('select public.finish_stage_report_job_v1($1,$2,$3::jsonb) as v',[j.id,j.lease_token,report===null?null:JSON.stringify(report)])).rows[0].v;
 const first=await claim();assert.equal(first.status,'claimed');assert.equal((await claim()).status,'busy');
 console.log('PASS: active lease prevents second claim');
 await q("update public.race_stage_team_report_jobs set lease_until=clock_timestamp()-interval '1 second'");
 assert.equal((await claim()).status,'idle');
 assert.equal((await q('select attempts from public.race_stage_team_report_jobs')).rows[0].attempts,1);
 await q("update public.race_stage_team_report_jobs set next_attempt_at=clock_timestamp()-interval '1 second'");
 const second=await claim();assert.equal(second.status,'claimed');assert.notEqual(first.job.lease_token,second.job.lease_token);
 const report={teamId:team,reportVersion:1};
 assert.equal((await finish(first.job,report)).status,'stale');
 console.log('PASS: abandoned attempt counted and stale lease rejected');
 assert.equal((await finish(second.job,report)).status,'completed');
 assert.equal((await q('select count(*)::int as n from public.race_stage_team_reports')).rows[0].n,1);
 assert.equal((await q('select lease_token from public.race_stage_team_report_jobs')).rows[0].lease_token,null);
 console.log('PASS: report persisted and lease released atomically');
 await q("update public.race_stage_team_report_jobs set status='pending',attempts=2,next_attempt_at=clock_timestamp()-interval '1 second'");
 const third=await claim();assert.equal(third.status,'claimed');assert.equal((await finish(third.job,null)).status,'failed');
 assert.equal((await q('select attempts from public.race_stage_team_report_jobs')).rows[0].attempts,3);
 console.log('PASS: third failed attempt is terminal');
}finally{try{await q('rollback');}finally{c.release();await pool.end();}}
