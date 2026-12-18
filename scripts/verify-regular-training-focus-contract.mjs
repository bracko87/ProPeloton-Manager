import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'

// The companion SQL regression verifies actual PostgreSQL behavior.
const read = path => readFileSync(path, 'utf8')
const values = text => [...text.matchAll(/'([a-z_]+)'/g)].map(match => match[1])
const sorted = items => [...new Set(items)].sort()
const menuBlock = source => {
  const match = source.match(/const REGULAR_TRAINING_FOCUS_OPTIONS\s*=\s*\[([\s\S]*?)\]\s*as const/)
  assert.ok(match, 'Regular training focus menu was not found')
  return match[1]
}
const dashboard = [...menuBlock(read('src/pages/dashboard/Training.tsx')).matchAll(/value:\s*'([a-z_]+)'/g)].map(match => match[1])
const profile = values(menuBlock(read('src/features/squad/components/RiderProfilePage.tsx')))
assert.ok(dashboard.length > 0 && profile.length > 0, 'Training menu must not be empty')
assert.equal(new Set(dashboard).size, dashboard.length, 'Duplicate training focus in dashboard')
for (const focus of profile) assert.ok(dashboard.includes(focus), 'Rider profile has unsupported focus ' + focus)

const migrationDir = 'supabase/migrations'
const names = readdirSync(migrationDir).filter(name => name.endsWith('.sql')).sort()
for (const constraint of [
  'club_regular_training_defaults_focus_chk',
  'rider_regular_training_plans_focus_chk',
  'rider_regular_training_daily_plans_focus_check',
]) {
  const pattern = new RegExp('add\\s+constraint\\s+' + constraint + '\\s+check\\s*\\(([^;]*)\\);', 'gi')
  let latest
  for (const name of names) {
    const matches = [...read(join(migrationDir, name)).matchAll(pattern)]
    if (matches.length) latest = { name, codes: values(matches.at(-1)[1]) }
  }
  assert.ok(latest, 'Missing migration definition for ' + constraint)
  assert.deepEqual(sorted(latest.codes), sorted(dashboard), constraint + ' does not match the dashboard (' + latest.name + ')')
}
console.log('Regular training focus contract passed: ' + dashboard.length + ' choices, 3 database checks, both menus.')
