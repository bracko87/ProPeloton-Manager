import {createRequire} from 'node:module'
import {execFileSync} from 'node:child_process'
import {mkdtempSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'
const require=createRequire(import.meta.url)
let pg;try{pg=require('pg')}catch{pg=require('../private-test/node_modules/pg')}
const root=process.env.PG_BIN ?? resolve('../private-test/node_modules/@embedded-postgres/linux-x64/native/bin')
const dir=mkdtempSync(join(tmpdir(),'ppm-race-load-')),db=join(dir,'db'),port=55683
const cmd=(n,args)=>execFileSync(join(root,n+(process.platform==='win32'?'.exe':'')),args,{stdio:'pipe'})
const read=n=>readFileSync(new URL(n,import.meta.url),'utf8')
let c,d,started=false
async function connect(){const x=new pg.Client({host:'127.0.0.1',port,user:'postgres',database:'postgres'});await x.connect();return x}
const val=async(q,client=c)=>(await client.query(q)).rows[0]
async function compareRun(){await c.query("TRUNCATE private.fixture_calls,public.race_engine_due_stage_watchdog_v1,public.race_engine_calculation_survival_audit_v1");const t=performance.now();const result=await val("select public.universal_race_calculation_guard_v1() as result");const elapsed=performance.now()-t;const stages=(await c.query("select stage_id,stage_start_game_at,calculation_due_game_at from public.race_engine_due_stage_watchdog_v1 order by stage_id")).rows;const calls=(await c.query("select kind,count(*)::int as n from private.fixture_calls group by kind order by kind")).rows;return {result,stages,calls,elapsed}}
try{
 cmd('initdb',['-D',db,'-A','trust','-U','postgres','--no-locale','--encoding=UTF8'])
 cmd('pg_ctl',['-D',db,'-l',join(dir,'server.log'),'-o','-h 127.0.0.1 -p '+port+' -c unix_socket_directories=','-w','start']);started=true
 c=await connect();d=await connect();await c.query('SET jit=off');await d.query('SET jit=off')
 await c.query(read('fixture.sql'));await c.query(read('original.sql'))
 const versions=(await c.query("select version()")).rows;console.log(versions[0].version)
 await compareRun();const old=await compareRun();
 async function notificationPlan(){await c.query('BEGIN');try{return (await c.query('EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) SELECT public.process_due_race_results_summary_notifications_v1()')).rows[0]['QUERY PLAN'][0]}finally{await c.query('ROLLBACK')}}
 const oldNotification=await notificationPlan()
 await c.query(read('install.sql'))
 await compareRun();await c.query('TRUNCATE private.ppm_race_watchdog_gate_v1');const next=await compareRun();const newNotification=await notificationPlan(); console.log('FINGERPRINTS',JSON.stringify((await c.query("select proname,md5(pg_get_functiondef(oid)) as fingerprint from pg_proc where pronamespace='public'::regnamespace and proname in ('universal_race_calculation_guard_v1','race_engine_due_stage_watchdog_run_v1','process_due_race_results_summary_notifications_v1') order by proname")).rows));console.log('Notification shared blocks baseline/candidate:',oldNotification.Plan['Shared Hit Blocks']+oldNotification.Plan['Shared Read Blocks'],newNotification.Plan['Shared Hit Blocks']+newNotification.Plan['Shared Read Blocks']);console.log('Notification execution time baseline/candidate:',oldNotification['Execution Time'],newNotification['Execution Time']);
 assert.deepEqual(next.result,old.result);assert.deepEqual(next.stages,old.stages);assert.deepEqual(next.calls,old.calls)
 console.log('PASS 1,762 stages: exact guard output, deadline calls, dispatch counts, watchdog stage IDs and timestamps; baseline '+old.elapsed.toFixed(1)+'ms / candidate '+next.elapsed.toFixed(1)+'ms')
 // Distinct time zones and calculation lead crossing midnight, including old overdue stages.
 for(const zone of ['Pacific/Kiritimati','America/Adak']){
   await c.query("SET TIME ZONE '"+zone+"'");await c.query("UPDATE private.fixture_clock SET t='2000-02-10 00:05'; UPDATE public.race_engine_runtime_control_v1 SET typescript_calculation_lead_hours=26; TRUNCATE private.ppm_race_watchdog_gate_v1")
   const optimized=await compareRun();await c.query(read('rollback.sql'));const original=await compareRun();assert.deepEqual(optimized.result,original.result);assert.deepEqual(optimized.stages,original.stages);assert.deepEqual(optimized.calls,original.calls);await c.query(read('install.sql'))
 }
 console.log('PASS date boundaries, 26-hour lead, old overdue stages, UTC+14 / UTC-10')
 await c.query("SET TIME ZONE 'UTC'; TRUNCATE private.fixture_calls,private.ppm_race_watchdog_gate_v1")
 const results=await Promise.all([val("select private.ppm_race_watchdog_deduplicated_v1() as v",c),val("select private.ppm_race_watchdog_deduplicated_v1() as v",d)])
 assert.equal(results.filter(x=>x.v.deduplicated===true).length,1);assert.equal((await val("select count(*)::int n from private.fixture_calls where kind='deadline'")).n,1)
 await c.query("UPDATE private.fixture_clock SET t=t+interval '1 minute'")
 await val("select private.ppm_race_watchdog_deduplicated_v1() as v");assert.equal((await val("select count(*)::int n from private.fixture_calls where kind='deadline'")).n,2)
 console.log('PASS concurrent watchdog calls deduplicated; next game minute still processes deadlines')
 assert.equal((await val('select count(*)::int n from private.ppm_race_notification_processed_v1')).n,135)
 await c.query('UPDATE private.fixture_notification_failure SET fail=true');await assert.rejects(val('select public.process_due_race_results_summary_notifications_v1()'),/injected notification failure/);assert.equal((await val('select count(*)::int n from private.ppm_race_notification_processed_v1')).n,135);await c.query('UPDATE private.fixture_notification_failure SET fail=false');console.log('PASS failed notification transaction does not mark unprocessed work');
 await Promise.all([val("select public.process_due_race_results_summary_notifications_v1()",c),val("select public.process_due_race_results_summary_notifications_v1()",d)])
 assert.equal((await val("select count(*)::int n from private.fixture_calls where kind='notification'")).n,4)
 assert.equal((await val("select count(distinct run_id)::int n from private.fixture_calls where kind='notification'")).n,4)
 await val("select public.process_due_race_results_summary_notifications_v1()")
 assert.equal((await val("select count(*)::int n from private.fixture_calls where kind='notification'")).n,4)
 console.log('PASS 135 historical notifications preserved, 4 pending delivered once under concurrency, subsequent scan empty')
 const quietNew=await notificationPlan()
 await c.query(read('rollback.sql'))
 assert.equal((await val("select to_regclass('private.ppm_race_notification_processed_v1') is null as ok")).ok,true)
 assert.equal((await val("select command from cron.job where jobid=60")).command,'select public.race_engine_due_stage_watchdog_run_v1();')
 await val("select public.process_due_race_results_summary_notifications_v1()")
 assert.equal((await val("select count(*)::int n from private.fixture_calls where kind='notification'")).n,4)
 const quietOld=await notificationPlan(); const blocks=x=>x.Plan['Shared Hit Blocks']+x.Plan['Shared Read Blocks']; console.log('Empty notification scan baseline/candidate:',blocks(quietOld),blocks(quietNew),'blocks;',quietOld['Execution Time'],quietNew['Execution Time'],'ms');assert(blocks(quietNew)<blocks(quietOld));
 console.log('PASS rollback restores original functions/cron; notification marker prevents duplicate delivery')
}finally{await c?.end();await d?.end();if(started)cmd('pg_ctl',['-D',db,'-m','immediate','-w','stop']);rmSync(dir,{recursive:true,force:true})}
