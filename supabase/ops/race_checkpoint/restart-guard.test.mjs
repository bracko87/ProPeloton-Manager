// Run in a disposable directory with @electric-sql/pglite@0.3.15.
// Copy this test and the accompanying SQL there, along with the two
// pre- or post-migration pg_get_functiondef exports named <function_name>.sql.
// Preserve line endings and terminate each definition with a semicolon.
// This fixture uses only in-memory tables. There is no network dispatcher.
import { PGlite } from "@electric-sql/pglite";
import fs from "node:fs";
import assert from "node:assert/strict";
const db = new PGlite();
const exec = (sql) => db.exec(sql);
const rows = async (sql) => (await db.query(sql)).rows;
const one = async (sql) => Object.values((await rows(sql))[0])[0];
const wd = "universal_race_stage_survival_recover_v1",
  claim = "universal_race_stage_claim_safe_step_v2";
await exec(`create table race_stage_simulation_runs(id uuid,stage_id uuid,race_id uuid,started_at timestamptz,created_at timestamptz,updated_at timestamptz,status text,engine_version text,simulation_mode text,result_summary_json jsonb);
create table race_stages(id uuid,stage_date date,planned_start_hour_number int,planned_start_minute int);
create table race_stage_safe_calculation_v1(stage_id uuid,race_id uuid,simulation_run_id uuid,status text,step int,checkpoint_text text,checkpoint_json jsonb,lease_expires_at timestamptz,lease_token uuid,step_attempt_count int,total_attempt_count int,updated_at timestamptz,workload_score int,trigger_reason text);
create table race_stage_authoritative_runs(stage_id uuid);
create table race_stage_results(stage_id uuid);
create table race_stage_calculation_quarantine_v1(stage_id uuid);
create table race_stage_automation_state(stage_id uuid,simulation_run_id uuid);
create table race_engine_calculation_survival_audit_v1(stage_id uuid,race_id uuid,simulation_run_id uuid,action text,reason text,details jsonb);
create table race_safe_checkpoint_shards_v1(stage_id uuid,simulation_run_id uuid);
create function get_current_game_timestamp() returns timestamp language sql as $$select '2000-01-31 14:04'::timestamp$$;
create function universal_race_stage_fail_calculation_v1(uuid,uuid,text,jsonb) returns void language sql as $$ update race_stage_simulation_runs set status='failed' where id=$2 $$;
create function universal_race_stage_survival_heartbeat_v1(uuid,uuid,text,jsonb) returns void language sql as $$select null::void$$;
create schema extensions;
create function extensions.pgp_sym_encrypt(text,text,text) returns bytea language sql as $$select null::bytea$$;`);
const patch = fs.readFileSync(
  "./20261225134215_race_checkpoint_restart_guard_v1.sql",
  "utf8",
);
// Rebuild the before-state when testing from the installed definitions.
// The migration validates both initial and final fingerprints.
for (const [f, delimiter] of [
  [wd, "$guard$"],
  [claim, "$owner$"],
]) {
  const source = fs.readFileSync(f + ".sql", "utf8");
  const inserted = patch.split(delimiter)[1];
  assert.ok(inserted);
  await exec(source.replace(inserted, ""));
}
console.log(
  await rows(
    "select proname,md5(pg_get_functiondef(oid)) fingerprint from pg_proc where proname in ('" +
      wd +
      "','" +
      claim +
      "')",
  ),
);
const setup = async () => {
  await exec(`truncate race_stage_simulation_runs,race_stages,race_stage_safe_calculation_v1,race_stage_authoritative_runs,race_stage_results,race_stage_calculation_quarantine_v1,race_stage_automation_state,race_engine_calculation_survival_audit_v1;
insert into race_stage_simulation_runs select gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),clock_timestamp()-interval '8 minutes',clock_timestamp()-interval '10 minutes',clock_timestamp()-interval '385 seconds','running','race_engine_ts_v1','deterministic_road_race_v1',jsonb_build_object('survival_phase','safe_mode_step_8_complete','calculation_contract','phase11b_claim_pending_v1','safe_checkpoint_progress_at',clock_timestamp()-interval '385 seconds');
insert into race_stages select stage_id,'2000-01-31',14,0 from race_stage_simulation_runs;
insert into race_stage_automation_state select stage_id,id from race_stage_simulation_runs;
insert into race_stage_safe_calculation_v1 select stage_id,race_id,id,'pending',8,'{"step8Substage":"teams","step8FrameCursor":64}','{}',null,null,0,19,updated_at,0,'stall' from race_stage_simulation_runs;`);
};
const watch = () => one("select " + wd + "()");
const take = () => one("select " + claim + "()");
const status = () => one("select status from race_stage_simulation_runs");
await setup();
await watch();
assert.equal(await status(), "failed");
assert.equal((await take()).status, "claimed");
console.log("Reproduced original failure and invalid claim");
await exec(patch);
console.log(
  await rows(
    "select proname,md5(pg_get_functiondef(oid)) fingerprint from pg_proc where proname in ('" +
      wd +
      "','" +
      claim +
      "')",
  ),
);
await setup();
await watch();
await watch();
assert.equal(await status(), "running");
let job = await take();
assert.equal(job.status, "claimed");
assert.equal(
  job.simulation_run_id,
  await one("select id from race_stage_simulation_runs"),
);
assert.equal(JSON.parse(job.checkpoint_text).step8FrameCursor, 64);
assert.equal((await take()).status, "idle");
console.log(
  "PASS restart recovery, repeated watchdog, cursor, original run, active lease",
);
for (const sql of [
  "update race_stage_simulation_runs set status='failed'",
  "update race_stage_simulation_runs set status='completed'",
  "update race_stage_simulation_runs set result_summary_json='{}'",
  "update race_stage_automation_state set simulation_run_id=gen_random_uuid()",
  "insert into race_stage_calculation_quarantine_v1 select stage_id from race_stage_simulation_runs",
  "insert into race_stage_authoritative_runs select stage_id from race_stage_simulation_runs",
]) {
  await setup();
  await exec(sql);
  assert.equal((await take()).status, "idle");
  assert.equal(
    await one("select total_attempt_count from race_stage_safe_calculation_v1"),
    19,
  );
}
console.log("PASS 6 invalid claim cases, no retries lost");
for (const sql of [
  "update race_stage_simulation_runs set started_at=now()-interval '31 minutes'",
  "update race_stage_safe_calculation_v1 set checkpoint_text='{}'",
  "update race_stage_simulation_runs set result_summary_json=result_summary_json-'safe_checkpoint_progress_at'",
  "insert into race_stage_calculation_quarantine_v1 select stage_id from race_stage_simulation_runs",
  "insert into race_stage_results select stage_id from race_stage_simulation_runs",
  "update race_stage_automation_state set simulation_run_id=gen_random_uuid()",
  "update race_stage_simulation_runs set result_summary_json=result_summary_json||jsonb_build_object('safe_checkpoint_progress_at',now()-interval '20 minutes')",
]) {
  await setup();
  await exec(sql);
  await watch();
  assert.equal(await status(), "failed", sql);
}
console.log("PASS 7 watchdog exclusions including hard limit");
await setup();
await exec(
  "update race_stage_simulation_runs set updated_at=now(),result_summary_json=result_summary_json||jsonb_build_object('safe_checkpoint_progress_at',now())",
);
await watch();
assert.equal(await status(), "running");
assert.equal((await take()).status, "claimed");
console.log("PASS healthy run");
await setup();
await exec(
  `insert into race_stage_safe_calculation_v1 select gen_random_uuid(),race_id,gen_random_uuid(),'pending',8,checkpoint_text,'{}',null,null,0,19,updated_at-interval '5 minutes',0,'stall' from race_stage_safe_calculation_v1`,
);
assert.equal(
  (await take()).simulation_run_id,
  await one("select id from race_stage_simulation_runs"),
);
console.log("PASS oldest orphan does not block eligible race");
await assert.rejects(exec(patch), /Unexpected race recovery definitions/);
console.log("PASS version drift rejected");
const wdSQL = await one(
  "select pg_get_functiondef('public." + wd + "()'::regprocedure)",
);
await exec(
  wdSQL.replaceAll(
    "pg_catalog.pg_postmaster_start_time()",
    "(now()-interval '6 minutes')",
  ),
);
await setup();
await watch();
assert.equal(await status(), "failed");
console.log("PASS grace expires even with pre-restart progress");
await db.close();
