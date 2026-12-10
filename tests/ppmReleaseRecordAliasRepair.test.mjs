import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const sql = readFileSync(new URL('../supabase/migrations/20261210063525_repair_ppm_release_record_alias_collision_v1.sql', import.meta.url), 'utf8')

test('December release repair uses distinct PL/pgSQL record and SQL alias names', () => {
  assert.match(sql, /v_job_to_restore record;/)
  assert.match(sql, /LEFT JOIN cron\.job release_job ON release_job\.jobid=s\.job_id/)
  assert.match(sql, /release_job\.jobid IS NULL OR release_job\.jobname IS DISTINCT FROM s\.job_name/)
  assert.match(sql, /FOR v_job_to_restore IN SELECT job_id/)
  assert.match(sql, /job_id:=v_job_to_restore\.job_id/)
  assert.match(sql, /Unexpected release function definition; refusing automatic repair/)
  assert.match(sql, /pg_advisory_xact_lock/)
  assert.doesNotMatch(sql, /cron\.schedule\(/)
})
test('historical repair does not invent launch machinery on fresh databases', () => {
  assert.match(sql, /to_regprocedure\('private\.ppm_december_2026_release_tick_v1\(\)'\) IS NULL/)
  assert.match(sql, /Release control exists but launch function is missing/)
})
