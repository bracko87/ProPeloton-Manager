// Requires retention-review.sql and a trusted transaction adapter.
// Run from existing daily scheduler only, not a public endpoint.
export async function cleanupExpiredReports({withTransaction,canRun,limit=100}){
 if(!Number.isInteger(limit)||limit<1||limit>100)throw Error('invalid_cleanup_limit');
 if(await canRun()!==true)return {status:'deferred'};
 return withTransaction(async({query})=>{
 const lock=await query('select pg_try_advisory_xact_lock(hashtextextended($1,0)) as acquired',['ppm-stage-report-worker-v1']);
 if(lock.rows[0]?.acquired!==true)return {status:'busy'};
 if(await canRun()!==true)return {status:'deferred'};
 const clock=await query('select public._get_current_game_clock_ts()::text as game_now',[]);
 const now=clock.rows[0]?.game_now;
 if(typeof now!=='string'||!now)return {status:'deferred'};
 const reports=await query('with expired as (select id from public.race_stage_team_reports where expires_game_at <= $1::timestamp order by expires_game_at,id limit $2 for update skip locked) delete from public.race_stage_team_reports r using expired e where r.id=e.id',[now,limit]);
 const jobs=await query('with expired as (select id from public.race_stage_team_report_jobs where expires_game_at <= $1::timestamp order by expires_game_at,id limit $2 for update skip locked) delete from public.race_stage_team_report_jobs j using expired e where j.id=e.id',[now,limit]);
 return {status:'completed',reports:reports.rowCount,jobs:jobs.rowCount};
 });
}
