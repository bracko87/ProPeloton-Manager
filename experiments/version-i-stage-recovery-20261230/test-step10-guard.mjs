import fs from 'node:fs';import assert from 'node:assert/strict';import {PGlite} from '@electric-sql/pglite';
const db=new PGlite();
await db.exec(`
create role anon;create role authenticated;create role service_role;
create table race_stage_safe_calculation_v1(stage_id uuid primary key,race_id uuid,simulation_run_id uuid,lease_token uuid,lease_expires_at timestamptz,status text,step int,step_attempt_count int,checkpoint_text text,last_error text,updated_at timestamptz,completed_at timestamptz);
create table race_stage_simulation_runs(id uuid primary key,stage_id uuid,status text,result_summary_json jsonb,failed_at timestamptz,error_message text,updated_at timestamptz);
create table race_stage_authoritative_runs(stage_id uuid);
create table race_stage_calculation_quarantine_v1(stage_id uuid primary key,reason text,attempt_count int,quarantined_at timestamptz,details jsonb);
create table race_stage_automation_state(stage_id uuid,simulation_run_id uuid,last_status text,last_error text,last_checked_at timestamptz,details jsonb,updated_at timestamptz);
create table race_engine_calculation_survival_audit_v1(stage_id uuid,race_id uuid,simulation_run_id uuid,action text,reason text,details jsonb);
create function universal_race_stage_survival_heartbeat_v1(uuid,uuid,text,jsonb) returns void language plpgsql as $$begin end$$;
`);
await db.exec(fs.readFileSync(new URL('./step10-failure-guard-candidate.sql',import.meta.url),'utf8'));
async function scenario(n,attempt,error,expected,contract='phase11b_claim_pending_v1',step=10,stale=false){
 const id='00000000-0000-4000-8000-'+String(n).padStart(12,'0'),run='10000000-0000-4000-8000-'+String(n).padStart(12,'0'),lease='20000000-0000-4000-8000-'+String(n).padStart(12,'0');
 await db.query("insert into race_stage_safe_calculation_v1(stage_id,race_id,simulation_run_id,lease_token,status,step,step_attempt_count,checkpoint_text) values($1,$1,$2,$3,'running',$4,$5,'PRESERVED')",[id,run,lease,step,attempt]);
 await db.query("insert into race_stage_simulation_runs(id,stage_id,status,result_summary_json) values($1,$2,'running',jsonb_build_object('calculation_contract',$3::text))",[run,id,contract]);
 await db.query('insert into race_stage_automation_state(stage_id,simulation_run_id) values($1,$2)',[id,run]);
 const res=(await db.query('select universal_race_stage_fail_safe_step_v1($1,$2,$3,$4) r',[id,run,stale?id:lease,error])).rows[0].r;assert.equal(res.status,expected);
 const after=(await db.query('select status,checkpoint_text from race_stage_safe_calculation_v1 where stage_id=$1',[id])).rows[0];assert.equal(after.checkpoint_text,'PRESERVED');assert.equal(after.status,expected==='retry_limit_handoff'?'failed':expected==='retry_pending'?'pending':'running');
 const count=(await db.query('select count(*) n from race_stage_calculation_quarantine_v1 where stage_id=$1',[id])).rows[0].n;assert.equal(Number(count),expected==='retry_limit_handoff'?1:0);
 console.log('PASS',n,expected);
}
await scenario(1,1,'Pilot replay synchronization failed: refusing degraded official publication.','retry_limit_handoff');
await scenario(2,1,'universal_race_stage_submit_chunked_calculation_v1: HTTP 520','retry_pending');
await scenario(3,3,'universal_race_stage_submit_chunked_with_receipt_v1: HTTP 520','retry_limit_handoff');
await scenario(4,3,'universal_race_stage_submit_chunked_calculation_v1: HTTP 520','submission_committed_reconcile_required','universal_phase11b_calculated_hidden_v1');
await scenario(5,1,'Pilot replay synchronization failed: refusing degraded official publication.','stale_lease','phase11b_claim_pending_v1',10,true);
await scenario(6,5,'Phase 7 + 8 acceptance audit failed: mismatch','retry_limit_handoff');
await scenario(7,5,'Pilot replay synchronization failed: refusing degraded official publication.','retry_pending','phase11b_claim_pending_v1',9);
await db.close();
