import assert from 'node:assert/strict';
import {PGlite} from '@electric-sql/pglite';
import {readFileSync} from 'node:fs';
import {runLeasedReport} from './runLeasedReport.mjs';
import {compactReportSections} from './compactReportSections.mjs';
const db=new PGlite(); const q=(s,p=[])=>db.query(s,p); const exec=s=>db.exec(s);
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const team='efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7',user=id(2),race=id(3),stage=id(4),run=id(5),rider=id(6),other=id(7),otherUser=id(8),otherStage=id(9),otherRun=id(10);
const scalar=async(s,p=[])=>Object.values((await q(s,p)).rows[0])[0];
const load=f=>exec(readFileSync(new URL('./sql/'+f,import.meta.url),'utf8'));
await exec(`create role anon; create role authenticated; create role service_role;
create schema private; create schema auth; create schema ppm_global_background_private;
create table auth.users(id uuid primary key,is_anonymous boolean);
create table public.clubs(id uuid primary key,owner_user_id uuid,deleted_at timestamptz,is_ai boolean);
create table public.race_stage_simulation_runs(id uuid primary key,status text,race_id uuid,stage_id uuid,result_summary_json jsonb,engine_version text default 'race_engine_ts_v1');
create table public.race_stage_automation_state(stage_id uuid primary key,race_id uuid,simulation_run_id uuid,last_status text,last_published_at timestamptz,details jsonb);
create table public.race_operations_stage_status_v1(stage_id uuid,race_id uuid,calculation_run_id uuid,results_published boolean,completion_status text,calculation_status text,is_cancelled boolean,results_published_at_real timestamptz);
create table public.race_stage_results(stage_id uuid,race_id uuid,team_id uuid,simulation_run_id uuid,rider_id uuid,rider_name_snapshot text,rank integer,status text,elapsed_seconds integer,gap_seconds integer,finish_points integer,sprint_points integer,mountain_points integer);
create table public.race_stages(id uuid primary key,race_id uuid,weather_cancelled boolean);
create table public.race_stage_authoritative_runs(stage_id uuid primary key,race_id uuid,simulation_run_id uuid);
create table public.race_stage_rider_states(simulation_run_id uuid,race_id uuid,stage_id uuid,team_id uuid,rider_id uuid,role_code text,start_stamina numeric,finish_stamina numeric,fatigue_before_stage numeric,fatigue_after_stage numeric,fatigue_gain numeric,unique(simulation_run_id,rider_id));
create index race_stage_results_simulation_run_idx on public.race_stage_results(simulation_run_id);
create table public.race_stage_incidents(race_id uuid,stage_id uuid,simulation_run_id uuid,team_id uuid,rider_id uuid,incident_type text,incident_severity text,km_marker numeric,phase_number integer,terrain_type text,time_loss_seconds integer,caused_dnf boolean);
create index idx_race_stage_incidents_run on public.race_stage_incidents(simulation_run_id);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
create function public._get_current_game_clock_ts() returns timestamp language sql stable as $$select current_setting('ppm.test_game_now')::timestamp$$;
create function public.user_has_premium_access_v1(uuid) returns boolean language sql stable as $$select current_setting('ppm.test_premium',true)='on'$$;
create table private.test_debits(user_id uuid,amount int,system_key text unique);
create function public.debit_user_coins_idempotent_v1(p_user_id uuid,p_amount int,p_reason text,p_system_key text,p_payload_json jsonb) returns boolean language plpgsql as $$begin insert into private.test_debits values(p_user_id,p_amount,p_system_key) on conflict do nothing;return found;end$$;
create table ppm_global_background_private.emergency_slots_v1(status text,ready_at timestamptz);
create table ppm_global_background_private.gate(singleton boolean,pending_buffer int,next_at timestamptz,server_started_at timestamptz,block_critical boolean);
insert into ppm_global_background_private.gate values(true,0,clock_timestamp(),pg_postmaster_start_time(),false);
create table ppm_global_background_private.requests(status text);
create function ppm_global_background_private.background_allowed() returns boolean language sql as $$select true$$;
insert into auth.users values('${user}',false),('${otherUser}',false);
insert into public.clubs values('${team}','${user}',null,false),('${other}','${otherUser}',null,false);
select set_config('request.jwt.claim.sub','${user}',false);
select set_config('ppm.test_game_now','2000-02-05 12:00:00',false);
select set_config('ppm.test_premium','off',false);`);
for(const f of ['storage-review.sql','jobs-review.sql','retention-review.sql','lease-review.sql','lease-claim-review.sql','click-lease-completion-review.sql','lease-deferral-review.sql','click-lease-evidence-review.sql','publication-clock-review.sql','on-demand-access-v2-review.sql','click-claim-review.sql'])await load(f);
const now=v=>q("select set_config('ppm.test_game_now',$1,false)",[v]);
const premium=v=>q("select set_config('ppm.test_premium',$1,false)",[v]);
const access=(s=stage,t=team)=>scalar('select public.get_my_stage_report_access_v2($1,$2)',[s,t]);
const request=(confirm=false,s=stage,t=team)=>scalar('select public.request_my_stage_report_v2($1,$2,$3)',[s,t,confirm]);
const claim=(s=stage,t=team,u=user)=>scalar('select public.claim_clicked_stage_report_v1($1,$2,$3)',[s,t,u]);
const jobs=()=>scalar('select count(*)::int from public.race_stage_team_report_jobs');
const debits=()=>scalar('select count(*)::int from private.test_debits');
const summary={verification_only:false,output_snapshot:{universalResult:{roadCommandResolution:{riders:[{teamId:team,riderId:rider,phases:[]},{teamId:other,riderId:id(11),phases:[]}]},replayTimeline:['private-opponent-replay']}}};
for(const [s,r] of [[stage,run],[otherStage,otherRun]]){
 await q("insert into public.race_stage_simulation_runs(id,status,race_id,stage_id,result_summary_json) values($1,'completed',$2,$3,$4)",[r,race,s,JSON.stringify(summary)]);
 await q("insert into public.race_stage_automation_state values($1,$2,$3,'pending',null,'{}')",[s,race,r]);
 await q("insert into public.race_operations_stage_status_v1 values($1,$2,$3,true,'done','done',false,clock_timestamp())",[s,race,r]);
 await q("insert into public.race_stage_results values($1,$2,$3,$4,$5,'Recorded rider',2,'finished',100,0,18,0,0)",[s,race,team,r,rider]);
 await q("insert into public.race_stage_authoritative_runs values($1,$2,$3)",[s,race,r]);
 await q('insert into public.race_stages values($1,$2,false)',[s,race]);
 await q("insert into public.race_stage_rider_states values($1,$2,$3,$4,$5,'sprinter',100,56,2,10.6,8.6)",[r,race,s,team,rider]);
}
assert.equal((await access()).status,'unavailable');
await exec("update public.race_stage_automation_state set last_status='published',last_published_at=clock_timestamp(),details=jsonb_build_object('results_published',true,'official_outputs_persisted',true,'publication_pending',false,'official_results_reveal_game_at','2000-02-05 12:00:00')");
assert.equal((await access()).status,'unavailable'); // defaults closed even for published participants
await q('insert into private.stage_report_pilot_teams_v2 values($1)',[team]);
assert.equal((await access()).status,'generate');assert.equal((await access()).coinCost,0);assert.equal(await jobs(),0);
assert.equal((await access(stage,other)).status,'unavailable');
await q("select set_config('request.jwt.claim.sub',$1,false)",[otherUser]);
assert.equal((await access(stage,other)).status,'unavailable'); // nonparticipant
await q("insert into public.race_stage_results values($1,$2,$3,$4,$5,'Other recorded rider',3,'finished',101,1,10,0,0)",[stage,race,other,run,id(11)]);
assert.equal((await access(stage,other)).status,'unavailable'); // participant, but not approved pilot
await exec('update private.stage_report_rollout_v2 set allow_all=true');
assert.equal((await access(stage,other)).status,'generate');assert.equal((await access(stage,other)).coinCost,0);
await exec('update private.stage_report_rollout_v2 set allow_all=false');
await q("select set_config('request.jwt.claim.sub',$1,false)",[user]);
assert.equal((await claim()).status,'idle');assert.equal(await jobs(),0);
await load('lightweight-on-demand-review.sql');
await exec('update private.stage_report_rollout_v2 set allow_all=true');
await assert.rejects(load('access-policy-3-7-review.sql'),/LECO-only pilot required/);
await exec('ROLLBACK');
await exec('update private.stage_report_rollout_v2 set allow_all=false');
await load('access-policy-3-7-review.sql');
await load('compact-sections-review.sql');
assert.equal((await access()).coinCost,3);
assert.equal((await access()).expiresGameAt,'2000-02-08T12:00:00');
assert.equal((await access()).storageExpiresGameAt,undefined);
await now('2000-02-08 11:59:59');assert.equal((await access()).coinCost,3);
await now('2000-02-08 12:00:00');assert.equal((await access()).status,'unavailable');
assert.equal((await request(true)).status,'unavailable');assert.equal(await jobs(),0);
await premium('on');assert.equal((await access()).coinCost,0);
await now('2000-02-12 11:59:59');assert.equal((await access()).coinCost,0);
await now('2000-02-12 12:00:00');assert.equal((await access()).status,'unavailable');
await premium('off');await now('2000-02-06 12:00:00');
assert.equal((await request()).status,'confirmation_required');assert.equal(await jobs(),0);assert.equal(await debits(),0);
assert.equal((await request(true)).status,'pending');assert.equal(await jobs(),1);assert.equal(await debits(),0);
assert.equal((await request(true)).status,'pending');assert.equal(await jobs(),1);
assert.equal(await scalar("select expires_game_at::text from public.race_stage_team_report_jobs"),'2000-02-12 12:00:00');
assert.equal((await claim(stage,team,otherUser)).status,'unavailable');
assert.equal((await claim(otherStage)).status,'idle');
await exec("insert into ppm_global_background_private.emergency_slots_v1 values('pending',clock_timestamp())");
assert.equal((await claim()).status,'deferred');
await exec('delete from ppm_global_background_private.emergency_slots_v1');
await exec("update ppm_global_background_private.gate set block_critical=true,next_at=clock_timestamp()+interval '1 minute'");
assert.equal((await claim()).status,'deferred');
await exec("update ppm_global_background_private.gate set next_at=clock_timestamp()-interval '1 second'");

assert.equal(typeof await scalar('select private.stage_report_lightweight_capacity_v1()'),'boolean');
// Only the fixture replaces the real load probe. Production has no override.
await exec("create or replace function private.stage_report_lightweight_capacity_v1() returns boolean language sql volatile security invoker set search_path=pg_catalog as \$\$select current_setting('ppm.test_capacity',true) IS DISTINCT FROM 'off'\$\$");
const light=(s=stage,t=team,u=user)=>scalar('select public.generate_lightweight_stage_report_v1($1,$2,$3)',[s,t,u]);
assert.equal((await light(stage,team,otherUser)).status,'unavailable');
assert.equal((await light(stage,other,otherUser)).status,'unavailable');
await now('2000-02-08 12:00:00');
assert.equal((await light()).status,'unavailable');
assert.equal(await debits(),0);
await now('2000-02-06 12:00:00');
await exec("select set_config('ppm.test_capacity','off',false)");
assert.equal((await light()).status,'deferred');assert.equal(await debits(),0);
await exec("select set_config('ppm.test_capacity','on',false)");
await exec("update ppm_global_background_private.gate set pending_buffer=1,next_at=clock_timestamp()+interval '1 hour'; insert into ppm_global_background_private.emergency_slots_v1 values('pending',clock_timestamp()); insert into ppm_global_background_private.requests values('pending')");
assert.equal((await claim()).status,'deferred'); // legacy scheduler still blocked
await q("insert into public.race_stage_incidents values($1,$2,$3,$4,$5,'mechanical','minor',10,1,'flat',6,false)",[race,stage,run,team,rider]);
await q("insert into public.race_stage_incidents values($1,$2,$3,$4,$5,'crash','major',12,1,'flat',99,true)",[race,stage,run,other,id(11)]);
await exec("set role service_role");
assert.equal((await light()).status,'completed');
await exec("reset role");
assert.equal(await debits(),0);
assert.equal((await access()).status,'unlock');
assert.equal((await request()).status,'confirmation_required');assert.equal(await debits(),0);
await exec("create or replace function public.debit_user_coins_idempotent_v1(p_user_id uuid,p_amount int,p_reason text,p_system_key text,p_payload_json jsonb) returns boolean language plpgsql as $$begin if current_setting('ppm.test_payment',true)='fail' then return false;end if; insert into private.test_debits values(p_user_id,p_amount,p_system_key) on conflict do nothing;return found;end$$");
await exec("select set_config('ppm.test_payment','fail',false)");
assert.equal((await request(true)).status,'payment_unavailable');assert.equal(await debits(),0);
await exec("select set_config('ppm.test_payment','ok',false)");
const opened=await request(true);assert.equal(opened.status,'ready');assert.equal(opened.report.results.length,1);assert.equal(opened.report.results[0].rider_name_snapshot,'Recorded rider');assert.equal(opened.report.recovery[0].finishEnergy,56);assert.equal(opened.report.recovery[0].fatigueAfterStage,10.6);
assert.equal(opened.report.evidenceSource,'official_stage_rows_v1');assert.equal(opened.report.tactics.length,0);assert.equal(opened.report.incidents.length,1);assert.equal(opened.report.incidents[0].incident_type,'mechanical');assert.equal(await debits(),1);
assert.equal((await request(true)).status,'ready');assert.equal(await debits(),1);
const compact=compactReportSections({stageId:stage,runId:run,teamId:team,report:{...opened.report,commands:[{riderId:rider,stageRole:'sprinter',phases:[{phaseNumber:2,savedCommand:'attack',resolvedCommand:'attack'}]}],tactics:[{riderId:rider,phaseNumber:2,status:'effective'}],recovery:[{riderId:rider,estimatedDaysToFullRecovery:2}],resources:[{supplyEnergySavingPct:3}],energy:[],objectives:[],suitability:[],recommendations:[]}});
const adopt=(v=compact)=>scalar('select private.adopt_stage_report_compact_sections_v1($1,$2,$3,$4)',[stage,team,run,JSON.stringify(v)]);
assert.equal(await adopt(),false); // 5-second report cooldown
await new Promise(r=>setTimeout(r,5100));
assert.equal(await adopt({...compact,runId:otherRun}),false);
assert.equal(await adopt({...compact,tactics:[{riderId:id(11),phaseNumber:2}]}),false);
assert.equal(await adopt(),true);
assert.equal(await adopt(),false); // duplicate/cooldown
for(const role of ['anon','authenticated','service_role'])assert.equal(await scalar("select has_function_privilege($1,'private.adopt_stage_report_compact_sections_v1(uuid,uuid,uuid,jsonb)','execute')",[role]),false);
const detailed=await request(true);
assert.equal(detailed.report.evidenceSource,'compact_recorded_sections_v1');
assert.equal(detailed.report.tactics[0].status,'effective');
assert.equal(detailed.report.recovery[0].estimatedDaysToFullRecovery,2);
assert.equal(detailed.report.recovery[0].finishEnergy,56);
assert.equal(detailed.report.resources[0].supplyEnergySavingPct,3);
assert.deepEqual(detailed.report.results,opened.report.results);
assert.deepEqual(detailed.report.incidents,opened.report.incidents);
assert.equal(await debits(),1);

assert.equal((await request(true,otherStage)).status,'pending');
assert.equal((await light(otherStage)).status,'deferred');
assert.equal(await scalar("select next_at>=clock_timestamp()+interval '4 seconds' from private.stage_report_click_gate_v1"),true);
await new Promise(r=>setTimeout(r,5100));
await q("update public.race_stage_team_report_jobs set lease_token=gen_random_uuid(),lease_until=clock_timestamp()+interval '60 seconds' where stage_id=$1",[otherStage]);
assert.equal((await light(otherStage)).status,'busy');
await q("update public.race_stage_team_report_jobs set lease_token=null,lease_until=null where stage_id=$1",[otherStage]);
await q("delete from public.race_stage_authoritative_runs where stage_id=$1",[otherStage]);
assert.equal((await light(otherStage)).status,'idle');
await q("insert into public.race_stage_authoritative_runs values($1,$2,$3)",[otherStage,race,otherRun]);
await q("delete from public.race_operations_stage_status_v1 where stage_id=$1",[otherStage]); // Dubai Stage 1's operational status aged out; authoritative publication remains.
await q("update public.race_stages set weather_cancelled=true where id=$1",[otherStage]);
assert.equal((await light(otherStage)).status,'idle');
await q("update public.race_stages set weather_cancelled=false where id=$1",[otherStage]);
await q("update public.race_stage_simulation_runs set result_summary_json=jsonb_build_object('padding',(select string_agg(md5(i::text),'') from generate_series(1,100000) i)) where id=$1",[otherRun]);
assert.equal(await scalar("select pg_column_size(result_summary_json)>1048576 from public.race_stage_simulation_runs where id=$1",[otherRun]),true);
const before=performance.now();
assert.equal((await light(otherStage)).status,'completed');
const compactMs=performance.now()-before;
assert.equal(await scalar("select count(*)::int from public.race_stage_team_reports"),2);
assert.equal(await scalar("select count(*)::int from public.race_stage_team_report_jobs where lease_token is not null"),0);
assert.equal(await scalar("select pending_buffer from ppm_global_background_private.gate"),1);
assert.equal(await scalar("select count(*)::int from ppm_global_background_private.requests"),1);
for(const role of ['anon','authenticated','service_role'])assert.equal(await scalar("select has_function_privilege($1,'public.generate_lightweight_stage_report_v1(uuid,uuid,uuid)','execute')",[role]),role==='service_role');
assert.equal(await scalar("select expires_game_at::text from public.race_stage_team_reports limit 1"),'2000-02-12 12:00:00');
const legacyRead=()=>scalar('select public.read_my_stage_report_v1($1,$2)',[stage,team]);
await now('2000-02-08 11:59:59');assert.equal((await access()).status,'ready');assert.equal((await legacyRead()).status,'ready');
await now('2000-02-08 12:00:00');assert.equal((await access()).status,'unavailable');assert.equal((await request(true)).status,'unavailable');assert.equal((await legacyRead()).status,'unavailable');
await premium('on');assert.equal((await access()).status,'ready');assert.equal((await request()).status,'ready');assert.equal(await debits(),1);
await now('2000-02-12 11:59:59');assert.equal((await access()).status,'ready');assert.equal((await legacyRead()).status,'ready');
await now('2000-02-12 12:00:00');assert.equal((await access()).status,'unavailable');assert.equal((await request(true)).status,'unavailable');assert.equal((await legacyRead()).status,'unavailable');assert.equal(await debits(),1);
console.log('PASS: compact recorded sections, LECO-only lightweight evidence, same report schema, race gate unaffected, 5-second cooldown, legacy lease exclusion, load deferral, authoritative run, large snapshot ignored, no duplicate debit, 3 coins / 3 days free-tier, 7 days Premium rules, service-only RPC; fixture generation '+compactMs.toFixed(1)+' ms');

// Optional actual official export, not checked into Git. Verify it against the
// independently observed live cache checksum before running this rehearsal.
if(process.env.PPM_REAL_REPORT_FIXTURE){
 const actual=JSON.parse(readFileSync(process.env.PPM_REAL_REPORT_FIXTURE,'utf8'));
 const realRun='5cb93b7f-bcb6-46b8-a526-a9f126698486', realStage=actual.stageId, realRace=actual.raceId;
 assert.equal(await scalar('select md5($1::jsonb::text)',[JSON.stringify(actual.report)]),'74e854b7031c0a276fb35af223aa3cba');
 const real=compactReportSections({stageId:realStage,runId:realRun,teamId:team,report:actual.report});
 const lightReport={...actual.report,evidenceSource:'official_stage_rows_v1',coverage:{...actual.report.coverage,commands:0,resources:0},
  commands:actual.report.commands.map(r=>({riderId:r.riderId,stageRole:r.stageRole,phases:[]})),
  recovery:actual.report.recovery.map(({estimatedDaysToFullRecovery,...r})=>r),tactics:[],energy:[],objectives:[],resources:[],suitability:[],recommendations:[]};
 await now('2000-02-15 09:36:00');await premium('on');
 await q("insert into public.race_stage_simulation_runs(id,status,race_id,stage_id,result_summary_json) values($1,'completed',$2,$3,'{}')",[realRun,realRace,realStage]);
 await q("insert into public.race_stage_automation_state values($1,$2,$3,'published',clock_timestamp(),jsonb_build_object('results_published',true,'official_outputs_persisted',true,'publication_pending',false,'official_results_reveal_game_at','2000-02-12 14:00:00'))",[realStage,realRace,realRun]);
 await q("insert into public.race_stage_authoritative_runs values($1,$2,$3)",[realStage,realRace,realRun]);
 for(const r of actual.report.results)await q("insert into public.race_stage_results values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)",[realStage,realRace,team,realRun,r.rider_id,r.rider_name_snapshot,r.rank,r.status,r.elapsed_seconds,r.gap_seconds,r.finish_points,r.sprint_points,r.mountain_points]);
 await q("insert into public.race_stage_team_reports(race_id,stage_id,team_id,simulation_run_id,report_version,report_data,expires_game_at) values($1,$2,$3,$4,1,$5,'2000-02-19 14:00:00')",[realRace,realStage,team,realRun,JSON.stringify(lightReport)]);
 // Local only: advance the fixture's report gate; production never overrides the gate.
 await exec("update private.stage_report_click_gate_v1 set next_at=clock_timestamp()-interval '1 second'");
 assert.equal(await scalar('select private.adopt_stage_report_compact_sections_v1($1,$2,$3,$4)',[realStage,team,realRun,JSON.stringify(real)]),true);
 const t0=performance.now(), complete=await request(false,realStage,team),elapsed=performance.now()-t0;
 assert.equal(complete.status,'ready');assert.deepEqual(complete.report.tactics,actual.report.tactics);
 assert.deepEqual(complete.report.resources,actual.report.resources);assert.deepEqual(complete.report.results,actual.report.results);
 assert.deepEqual(complete.report.recovery.map(r=>r.estimatedDaysToFullRecovery),actual.report.recovery.map(r=>r.estimatedDaysToFullRecovery));
 assert.equal(await debits(),1);
 console.log('PASS actual Figueira report checksum and local overlay: '+complete.report.results.length+' riders, '+complete.report.tactics.length+' phase assessments, '+complete.report.recovery.length+' recovery rows, '+new TextEncoder().encode(JSON.stringify(real)).byteLength+' compact JSON bytes, '+elapsed.toFixed(1)+' ms fixture read');
}
await db.close();

