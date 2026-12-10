import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8')
const grace = read('supabase/migrations/20261210082218_repair_ppm_restart_grace_and_inactivity_gateway_v1.sql')
const vault = read('supabase/migrations/20261210082403_ppm_inactivity_vault_credential_v2.sql')
const monitor = read('supabase/migrations/20261210082525_ppm_monitor_scheduled_http_endpoints_v1.sql')
const edge = read('supabase/functions/process-team-inactivity/index.ts')

test('restart grace is bounded by verified schedules and maintenance evidence', () => {
  assert.match(grace, /process-team-inactivity-daily-0600-utc','0 6 \* \* \*'/)
  assert.match(grace, /import-cycling-world-news-every-6-hours','17 \*\/6 \* \* \*'/)
  assert.match(grace, /j\.active AND j\.schedule=s\.expected_schedule/)
  assert.match(grace, /snap\.originally_active/)
  assert.match(grace, /last_run,'-infinity'::timestamptz\)<resumed_at/)
  assert.match(grace, /first_due_at\+interval '15 minutes'/)
})
test('new inactivity credential is generated in Vault and validation is worker-only', () => {
  assert.match(vault, /gen_random_bytes\(32\)/)
  assert.match(vault, /FROM PUBLIC,anon,authenticated/)
  assert.match(vault, /TO service_role/)
  assert.match(edge, /ppm_validate_inactivity_cron_secret_v2/)
  assert.match(edge, /authorized = valid === true/)
  assert.match(edge, /return jsonResponse\(\{ ok: false, error: 'Unauthorized' \}, 401\)/)
})
test('scheduled HTTP outcomes are checked rather than treating dispatch as success', () => {
  assert.match(monitor, /net\._http_response/)
  assert.match(monitor, /r\.status_code BETWEEN 200 AND 299/)
  assert.match(monitor, /failedEmails/)
  assert.match(monitor, /No HTTP response within five minutes/)
  assert.match(monitor, /raise_system_incident_v1/)
  assert.match(monitor, /resolve_system_incident_by_dedupe_v1/)
  assert.match(monitor, /ppm-scheduled-http-response-monitor-v1','\*\/5 \* \* \* \*'/)
})
