// Internal worker. withTransaction must pin one connection and commit/rollback.
// canRun must consult authoritative workload state; no default permissive gate.
export async function processReportJob({key,withTransaction,canRun,generate}){
 if(!key?.stageId||!key?.teamId||!key?.simulationRunId||!Number.isInteger(key.reportVersion)||key.reportVersion<1)throw new Error('invalid_report_key');
 if(await canRun()!==true)return {status:'deferred'};
 return withTransaction(async({query,cache})=>{
 const lock=await query('select pg_try_advisory_xact_lock(hashtextextended($1,0)) as acquired',['ppm-stage-report-worker-v1']);
 if(lock.rows[0]?.acquired!==true)return {status:'busy'};
 if(await canRun()!==true)return {status:'deferred'};
 const existing=await cache.get(key);
 if(existing!==null)return {status:'cached',report:existing};
 const report=await generate({query,key});
 return {status:'generated',report:await cache.put(key,report)};
 });
}
