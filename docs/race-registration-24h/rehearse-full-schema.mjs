#!/usr/bin/env node
// Full-schema rehearsal ONLY. No production connections, deployment, or activation.
// Prerequisite: restore a sanitized, complete schema into a disposable local PostgreSQL
// database named registration_v2_rehearsal. See README. Password via local pgpass or
// PGPASSWORD; do not put production credentials in this environment.
import { readFileSync } from 'node:fs'
import { spawnSync } from 'node:child_process'

const files = [
  'runtime-policy-candidate.sql',
  'runtime-hooks-candidate.sql',
  'runtime-notifications-candidate.sql',
  'runtime-rollout-candidate.sql',
  'runtime-calendar-candidate.sql',
  'runtime-security-candidate.sql',
  'runtime-finalizer-candidate.sql',
  'runtime-engine-handoff-candidate.sql',
]
if (process.env.REGISTRATION_V2_LOCAL_REHEARSAL !== 'YES') {
  throw new Error('Set REGISTRATION_V2_LOCAL_REHEARSAL=YES only for the restored disposable local database.')
}
const port = process.env.REGISTRATION_V2_LOCAL_PORT || '5432'
if (!/^\d{1,5}$/.test(port) || Number(port) < 1 || Number(port) > 65535) throw new Error('Invalid local port')
const env = { ...process.env }
delete env.PGSERVICE
delete env.PGSERVICEFILE
delete env.PGOPTIONS
delete env.PGHOSTADDR
const preflight = `
DO $local_only$
BEGIN
 IF current_database() <> 'registration_v2_rehearsal' THEN
   RAISE EXCEPTION 'Refusing to run outside registration_v2_rehearsal';
 END IF;
 IF current_setting('server_version_num')::integer / 10000 <> 17 THEN
   RAISE EXCEPTION 'Expected PostgreSQL 17 for full-schema rehearsal';
 END IF;
 IF to_regclass('public.race_preparations') IS NULL OR to_regclass('finance.transactions') IS NULL
    OR to_regprocedure('public.process_due_game_notifications_v1()') IS NULL
    OR to_regprocedure('public.race_engine_due_stage_watchdog_run_v1()') IS NULL THEN
   RAISE EXCEPTION 'Restore the full baseline schema first; synthetic fixture is not sufficient';
 END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','finance') AND c.relkind IN ('r','p','v','m')) < 500 THEN
   RAISE EXCEPTION 'Incomplete baseline schema; refusing partial rehearsal';
 END IF;
 -- The rehearsal must be schema-only, not a clone containing customer rows.
 -- The client is pinned to 127.0.0.1 below. PostgreSQL may report a private
 -- bridge address inside a disposable Docker container, so don't reject that.
 IF EXISTS(SELECT 1 FROM public.clubs LIMIT 1) OR EXISTS(SELECT 1 FROM public.races LIMIT 1) THEN
   RAISE EXCEPTION 'Rehearsal baseline must not contain club or race records; restore schema only';
 END IF;
 IF to_regclass('auth.users') IS NULL THEN
   RAISE EXCEPTION 'Full Supabase auth schema must be present';
 END IF;
 IF EXISTS(SELECT 1 FROM auth.users LIMIT 1) THEN
   RAISE EXCEPTION 'Rehearsal baseline must not contain user accounts';
 END IF;
 IF to_regclass('private.registration_v2_rollout') IS NOT NULL THEN
   RAISE EXCEPTION 'Use a freshly restored disposable database';
 END IF;
END $local_only$;
`
const referenceSeed = readFileSync(new URL('rehearsal-reference-data.sql', import.meta.url), 'utf8')
const statements = files.map(file => {
  const sql = readFileSync(new URL(file, import.meta.url), 'utf8')
  const lines = sql.replace(/\r\n/g, '\n').split('\n')
  if (lines.filter(l => l.trim() === 'BEGIN;').length !== 1 ||
      lines.filter(l => l.trim() === 'COMMIT;').length !== 1) {
    throw new Error('Unexpected transaction structure: ' + file)
  }
  return '\\echo Rehearsing ' + file + '\n' +
    lines.filter(l => !['BEGIN;', 'COMMIT;'].includes(l.trim())).join('\n')
})
const postflight = `
DO $off$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM private.registration_v2_rollout WHERE singleton AND enabled IS FALSE) THEN
   RAISE EXCEPTION 'Rollout must remain disabled';
 END IF;
 IF EXISTS (SELECT 1 FROM public.race_entry_rules WHERE metadata #>> '{registration_v2,version}'='2') THEN
   RAISE EXCEPTION 'Unexpected opted-in race before deliberate sandbox activation';
 END IF;
END $off$;
`
// Default is rollback, including all DDL. This is installation rehearsal only.
// The explicit KEEP flag is for the disposable database, never production.
const ending = process.env.REGISTRATION_V2_KEEP_LOCAL_INSTALL === 'YES' ? 'COMMIT;' : 'ROLLBACK;'
const sql = ['\\set VERBOSITY verbose', 'BEGIN;', preflight, '\\echo Seeding rehearsal-only reference catalog', referenceSeed, ...statements, postflight, ending].join('\n')
const result = spawnSync('psql', ['-X','-v','ON_ERROR_STOP=1','-h','127.0.0.1','-p',port,'-d','registration_v2_rehearsal','-f','-'], {
  input: sql, encoding: 'utf8', env, maxBuffer: 32*1024*1024,
})
if (result.stdout) process.stdout.write(result.stdout)
if (result.stderr) process.stderr.write(result.stderr)
if (result.error) throw result.error
if (result.status !== 0) process.exit(result.status ?? 1)
console.log('Full-schema SQL installation rehearsal completed: ' + ending + ' rollout remains disabled.')
