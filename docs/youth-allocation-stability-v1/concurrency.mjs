import pg from 'pg';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { readFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import { performance } from 'node:perf_hooks';
const dir=mkdtempSync(join(tmpdir(),'ppm-youth-native-'));
const root=join(process.cwd(),'node_modules','@embedded-postgres',process.platform==='win32'?'windows-x64':'linux-x64','native','bin');
const bin=n=>join(root,n+(process.platform==='win32'?'.exe':''));
const dbdir=join(dir,'db');
const port=55491;
const run=(n,args)=>execFileSync(bin(n),args,{stdio:'pipe'});
const clients=[];
const file=n=>readFileSync(new URL(n,import.meta.url),'utf8');
const pass=s=>console.log('PASS '+s);
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let started=false;
try {
 run('initdb',['-D',dbdir,'-A','trust','-U','postgres','--no-locale','--encoding=UTF8']);run('pg_ctl',['-D',dbdir,'-l',join(dir,'server.log'),'-o','-h 127.0.0.1 -p '+port+' -c timezone=UTC -c unix_socket_directories=','-w','start']);started=true;
 const connect=async()=>{let c=new pg.Client({host:'127.0.0.1',port,user:'postgres',database:'postgres'});c.on('error',()=>{});await c.connect();clients.push(c);return c};
 let admin=await connect(), clock=await connect(), worker=await connect(), reader1=await connect(),reader2=await connect();
 const q=async(c,s,p=[])=>{const r=await c.query(s,p);return r.rows?.[0]};
 console.log((await q(admin,'select version()')).version);
 await admin.query(file('fixture.sql'));await admin.query(file('original.sql'));await admin.query(file('cancel-original.sql'));
 // Synthetic representative population; exact allocation/caller/runtime/cancellation code, external dependencies are fixtures.
 await admin.query(`
 CREATE TABLE test_work(delay_seconds double precision NOT NULL, prepare boolean NOT NULL);
 INSERT INTO test_work VALUES(0.02,false);
 INSERT INTO public.youth_academies(id,is_active,is_ai) SELECT md5('academy'||i)::uuid,true,i<=398 FROM generate_series(1,463) i;
 INSERT INTO public.youth_races(id,status,race_date,season_number,metadata,target_teams,team_limit)
 SELECT md5('race'||i)::uuid,'scheduled',date '2000-02-09'+((i-1)/2),1,'{"calendar_source":"youth_hierarchy_v1"}',6,20 FROM generate_series(1,24) i;
 INSERT INTO public.youth_race_stages(race_id,status,stage_date,planned_start_hour_number,planned_start_minute)
 SELECT id,'scheduled',race_date,12,0 FROM public.youth_races;
 UPDATE public.youth_race_stages SET planned_start_hour_number=0,planned_start_minute=1 WHERE race_id=md5('race1')::uuid;
 INSERT INTO public.youth_race_entries(race_id,status,academy_id) SELECT md5('race1')::uuid,'entered',md5('academy'||i)::uuid FROM generate_series(1,6)i;
 CREATE OR REPLACE FUNCTION public.sync_youth_scheduled_race_invitations_v2(int) RETURNS void LANGUAGE plpgsql AS $$
 DECLARE d double precision; prep boolean; n bigint;
 BEGIN
 IF (SELECT fail FROM test_failure) THEN RAISE EXCEPTION 'fixture failure'; END IF;
 SELECT delay_seconds,prepare INTO d,prep FROM test_work;
 SELECT count(*) INTO n FROM public.youth_academies a CROSS JOIN public.youth_races r WHERE a.is_active AND a.is_ai AND r.status='scheduled';
 INSERT INTO test_events(name) VALUES('allocate');
 IF prep THEN
   -- Emulates an uncommitted allocation/lineup change with an actual conflicting row lock.
   PERFORM 1 FROM public.youth_races WHERE id=md5('race1')::uuid FOR UPDATE;
 END IF;
 PERFORM pg_sleep(d);
 IF prep THEN
   INSERT INTO public.youth_riders(id,academy_id)
     SELECT md5(e.academy_id::text||i)::uuid,e.academy_id FROM public.youth_race_entries e CROSS JOIN generate_series(1,4)i WHERE e.race_id=md5('race1')::uuid ON CONFLICT DO NOTHING;
   INSERT INTO public.youth_race_lineups(entry_id,youth_rider_id)
     SELECT e.id,r.id FROM public.youth_race_entries e JOIN public.youth_riders r ON r.academy_id=e.academy_id
     WHERE e.race_id=md5('race1')::uuid AND NOT EXISTS(SELECT 1 FROM public.youth_race_lineups l WHERE l.entry_id=e.id AND l.youth_rider_id=r.id);
 END IF;
 END $$;
 UPDATE public.game_state SET game_at='2000-02-07 08:00';
 `);
 const volume=await q(admin,"SELECT count(*)::int AS all_count,count(*) FILTER(WHERE is_ai AND is_active)::int AS ai FROM public.youth_academies");
 assert.deepEqual(volume,{all_count:463,ai:398});pass('463 academies / 398 active AI / 24 youth races seeded');
 async function ticks(n){
  const times=[];let deferred=0;
  for(let i=0;i<n;i++){
   const t=performance.now();
   await clock.query('BEGIN');
   try{
    await clock.query("UPDATE public.game_state SET game_at=game_at+interval '1 minute' WHERE id");
    const {r}=await q(clock,"SELECT public.run_hourly_game_processors_v1(false) r");
    assert.equal(r.success,true,JSON.stringify(r));
    if(r.youth_race_runtime_result?.status==='deferred_allocation_busy')deferred++;
    await clock.query('COMMIT');
   }catch(e){await clock.query('ROLLBACK');throw e}
   times.push(performance.now()-t);
  }
  return {count:n,deferred,avg_ms:times.reduce((a,b)=>a+b,0)/n,max_ms:Math.max(...times)}
 }
 const before=await ticks(100);console.log('BASELINE',JSON.stringify(before));pass('100 baseline clock transactions');
 await admin.query(file('install.sql'));
 await admin.query("UPDATE public.game_state SET game_at='2000-02-08 23:45'; UPDATE test_work SET delay_seconds=3,prepare=true");
 // Start an actual independent worker and wait until it holds its row lock and is sleeping.
 let pending=worker.query("SELECT private.ppm_youth_allocation_worker_v1() r");
 for(let i=0;i<100;i++){
   const s=await q(admin,"SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE pid=$1 AND wait_event='PgSleep') alive",[worker.processID]);
   if(s.alive)break;if(i===99)throw Error('worker never entered fixture slow stage');await sleep(20);
 }
 const due=await q(admin,"SELECT public.process_due_youth_race_runtime_v2(timestamp '2000-02-09 00:01') r");
 assert.equal(due.r.status,'deferred_allocation_busy');pass('direct runtime cannot bypass busy-worker gate');
 const daily=await q(admin,"SELECT public.process_youth_race_day_v1(date '2000-02-08') r");
 assert.equal(daily.r.race_runtime.status,'deferred_allocation_busy');pass('daily path defers youth runtime while busy');
 const poll=async(c,n)=>{let max=0;for(let i=0;i<n;i++){let t=performance.now();const r=await q(c,"SELECT (SELECT game_at FROM public.game_state WHERE id) AS game_at, (SELECT count(*) FROM public.youth_races WHERE status='scheduled') AS race_count");assert.ok(r.game_at);max=Math.max(max,performance.now()-t)}return {count:n,max_ms:max}};
 const [after,p1,p2]=await Promise.all([ticks(100),poll(reader1,100),poll(reader2,100)]);
 console.log('OPTIMIZED',JSON.stringify(after));console.log('PLAYER_READS',JSON.stringify([p1,p2]));
 assert.equal(after.count,100);assert.equal(after.deferred,100);assert.ok(after.max_ms<1000);assert.ok(p1.max_ms<1000&&p2.max_ms<1000);
 assert.equal((await q(admin,"SELECT status FROM public.youth_races WHERE id=md5('race1')::uuid")).status,'scheduled');
 assert.equal((await q(admin,"SELECT count(*)::int n FROM public.youth_race_lineups")).n,0);
 pass('100 clock transactions + 200 independent reads while actual worker is uncommitted; due race not cancelled');
 const outcome=(await pending).rows[0].r;assert.equal(outcome.status,'completed');
 assert.equal((await q(admin,"SELECT count(*)::int n FROM public.youth_race_lineups")).n,24);
 const resume=await ticks(1);assert.equal(resume.deferred,0);
 assert.equal((await q(admin,"SELECT status FROM public.youth_races WHERE id=md5('race1')::uuid")).status,'completed');
 assert.equal((await q(admin,"SELECT status FROM public.youth_race_stages WHERE race_id=md5('race1')::uuid")).status,'completed');
 pass('overdue stage resumed after commit with valid lineups; no false cancellation');
 // Legitimately underfilled race still cancels after cutoff.
 await admin.query("UPDATE public.youth_race_stages SET stage_date='2000-02-09',planned_start_hour_number=1,planned_start_minute=0 WHERE race_id=md5('race2')::uuid");
 await ticks(1);assert.equal((await q(admin,"SELECT status FROM public.youth_races WHERE id=md5('race2')::uuid")).status,'cancelled');pass('legitimate insufficient field still cancels');
 // Human application priority, same-day retry and worker failure recovery.
 await admin.query("UPDATE test_work SET delay_seconds=0,prepare=false; INSERT INTO public.youth_race_invitations(race_id,academy_id,status,metadata) VALUES(md5('race3')::uuid,md5('academy463')::uuid,'pending','{\"manual_manager_application\":true}')");
 let wr=(await q(worker,"SELECT private.ppm_youth_allocation_worker_v1() r")).r;assert.equal(wr.status,'completed');
 assert.equal((await q(admin,'select status from public.youth_race_invitations')).status,'accepted');
 pass('due human application accepted by scheduled worker fixture');
 await admin.query("UPDATE public.game_state SET game_at='2000-02-09 02:00'; UPDATE test_failure SET fail=true; UPDATE private.ppm_youth_allocation_worker_state_v1 SET last_success_game_date='2000-02-08'");
 wr=(await q(worker,"SELECT private.ppm_youth_allocation_worker_v1() r")).r;assert.equal(wr.status,'failed');
 assert.equal((await q(worker,"SELECT private.ppm_youth_allocation_worker_v1() r")).r.status,'retry_backoff');
 await ticks(1);
 await admin.query("UPDATE test_failure SET fail=false; UPDATE private.ppm_youth_allocation_worker_state_v1 SET last_attempt_at=clock_timestamp()-interval '11 minutes'");
 assert.equal((await q(worker,"SELECT private.ppm_youth_allocation_worker_v1() r")).r.status,'completed');
 pass('failed worker does not stop clock; persisted backoff and retry work');
 // Interrupt the real native server during an uncommitted worker transaction.
 await admin.query("UPDATE test_work SET delay_seconds=5; UPDATE private.ppm_youth_allocation_worker_state_v1 SET last_success_game_date='2000-02-08'");
 const interrupted=worker.query("SELECT private.ppm_youth_allocation_worker_v1() r").then(()=>false,()=>true);
 for(let i=0;i<100;i++){
   const s=await q(admin,"SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE pid=$1 AND wait_event='PgSleep') alive",[worker.processID]);
   if(s.alive)break;if(i===99)throw Error('restart test worker never entered sleep');await sleep(20);
 }
 run('pg_ctl',['-D',dbdir,'-m','fast','-w','stop']);started=false;
 assert.equal(await interrupted,true);
 for(const c of clients.splice(0))await c.end().catch(()=>{});
 run('pg_ctl',['-D',dbdir,'-l',join(dir,'server.log'),'-o','-h 127.0.0.1 -p '+port+' -c timezone=UTC -c unix_socket_directories=','-w','start']);started=true;
 admin=await connect(); clock=await connect(); worker=await connect();
 assert.equal((await q(admin,"SELECT last_success_game_date::text d FROM private.ppm_youth_allocation_worker_state_v1")).d,'2000-02-08');
 await admin.query("UPDATE test_work SET delay_seconds=0");
 assert.equal((await q(worker,"SELECT private.ppm_youth_allocation_worker_v1() r")).r.status,'completed');
 await ticks(1);
 pass('native server stop/restart rolls back in-flight allocation and worker resumes');
 await admin.query(file('rollback.sql'));
 assert.equal((await q(admin,"SELECT count(*)::int n FROM cron.job")).n,0);
 assert.equal((await q(admin,"SELECT md5(prosrc) h FROM pg_proc WHERE oid='public.process_due_youth_race_runtime_v2(timestamp without time zone)'::regprocedure")).h,'ae8490d90b008e48ef069a49faaf30b9');
 assert.equal((await q(admin,"SELECT md5(prosrc) h FROM pg_proc WHERE oid='public.run_hourly_game_processors_v1(boolean)'::regprocedure")).h,'1cb021705b5319971fe0228b0ac69cba');
 await ticks(1);pass('rollback restores original runtime/clock and removes job; old clock still works');
 console.log('NATIVE CONCURRENCY REGRESSION PASS');
} catch(e){console.error(e?.message,e?.stack,e?.stderr?.toString());try{console.error(readFileSync(join(dir,'server.log'),'utf8'))}catch{};process.exitCode=1}
finally{for(const c of clients)await c.end().catch(()=>{});if(started)run('pg_ctl',['-D',dbdir,'-m','fast','-w','stop']);rmSync(dir,{recursive:true,force:true})}
