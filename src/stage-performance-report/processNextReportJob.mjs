import {jobRetryPolicy} from './jobRetryPolicy.mjs';
// Trusted internal worker; transaction adapter must pin one connection.
// generate must validate official run and team eligibility before persistence.
export async function processNextReportJob({withTransaction,canRun,generate,now=Date.now,retention=false}){
 if(await canRun()!==true)return {status:'deferred'};
 return withTransaction(async({query,cache})=>{
 const lock=await query('select pg_try_advisory_xact_lock(hashtextextended($1,0)) as acquired',['ppm-stage-report-worker-v1']);
 if(lock.rows[0]?.acquired!==true)return {status:'busy'};
 if(await canRun()!==true)return {status:'deferred'};
 const {rows}=await query("select * from public.race_stage_team_report_jobs where status='pending' and next_attempt_at<=now()"+(retention?" and expires_game_at > public._get_current_game_clock_ts()":"")+" order by next_attempt_at,id limit 1 for update",[]);
 const job=rows[0];if(!job)return {status:'idle'};
 const key={raceId:job.race_id,stageId:job.stage_id,teamId:job.team_id,simulationRunId:job.simulation_run_id,reportVersion:job.report_version,...(retention?{retention:true}:{})};
 await query('savepoint report_generation',[]);
 let outcome;
 try{
 const existing=await cache.get(key);
 if(existing!==null)outcome='cached';
 else{await cache.put(key,await generate({query,key}));outcome='generated';}
 }catch(error){
 await query('rollback to savepoint report_generation',[]);
 outcome='error';
 }
 await query('release savepoint report_generation',[]);
 const next=jobRetryPolicy({attempts:job.attempts,outcome,nowMs:now()});
 await query('update public.race_stage_team_report_jobs set status=$2,attempts=$3,next_attempt_at=$4 where id=$1',[job.id,next.status,next.attempts,next.nextAttemptAt]);
 return {status:next.status,outcome,jobId:job.id};
 });
}
