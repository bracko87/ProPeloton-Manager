import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { transformSync } from 'esbuild'

const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8')
const calendar = read('src/pages/dashboard/CalendarPage.tsx')
const rider = read('src/features/squad/components/RiderProfilePage.tsx')
const terrain = read('src/components/RaceTerrainBadge.tsx')
const helper = calendar.slice(calendar.indexOf('function isRacePlannedForUser'), calendar.indexOf('function cleanRouteCity')) + '\n' + terrain.slice(terrain.indexOf('const RACE_TERRAIN_TYPES'), terrain.indexOf('const TERRAIN_ICON_PATHS')).replace('export function getRaceTerrains', 'function getRaceTerrains')
const compiled = transformSync(helper + '\nexport {isRacePlannedForUser, getRaceTerrains}', {loader:'ts',format:'esm'}).code
const {isRacePlannedForUser, getRaceTerrains} = await import('data:text/javascript;base64,' + Buffer.from(compiled).toString('base64'))

test('only confirmed and pending applications appear in personal planner', () => {
  for (const status of ['accepted','applied','APPLIED']) assert.equal(isRacePlannedForUser({existing_application_status:status}), true)
  for (const status of [null,'withdrawn','declined','missed_startlist','cancelled','open']) assert.equal(isRacePlannedForUser({existing_application_status:status}), false)
  assert.match(calendar, /plannedSeasonRaceEntries\.filter/)
  assert.match(calendar, /'applied'\s*\? 'bg-amber/)
})

test('terrain comes from stage rows, preserving mixed tours and TT formats', () => {
  const stages = (...types) => types.map(terrain_type => ({terrain_type}))
  assert.deepEqual(getRaceTerrains(stages('flat','flat')), ['flat'])
  assert.deepEqual(getRaceTerrains(stages('mountain','hilly','cobbled')), ['mountain','hilly','cobbled'])
  assert.deepEqual(getRaceTerrains(stages('individual_time_trial','team_time_trial','prologue')), ['timeTrial'])
  assert.deepEqual(getRaceTerrains(stages(null,'unknown')), [])
  assert.match(calendar,/stage_date, terrain_type, weather_cancelled/)
  assert.match(calendar,/premiumRaceFilters\.terrain === 'mixed' \? terrains\.length < 2/)
})

test('all terrain labels exist in all eight languages', () => {
  for (const locale of ['en','de','es','fr','it','hr','sr-Latn','ru']) {
    const data = JSON.parse(read('src/i18n/locales/' + locale + '/calendarPage.json'))
    for (const key of ['label','all','flat','hilly','mountain','timeTrial','cobbled','mixed']) assert.ok(data.terrain[key], locale + ':' + key)
  }
})

test('owned rider overview preserves image and places skills before FTP', () => {
  const overview = rider.slice(rider.indexOf("{activeTab === 'overview' && ("), rider.indexOf("{activeTab === 'contract' && ("))
  assert.ok(overview.indexOf("ownedProfile.riderImage") >= 0)
  assert.ok(overview.indexOf("ownedProfile.riderImage") < overview.indexOf("skills.skillAttributes"))
  assert.ok(overview.indexOf("skills.skillAttributes") < overview.indexOf("<RiderPowerProfile"))
  assert.equal(overview.match(/<RiderPowerProfile/g).length,1)
  assert.equal(overview.match(/skills\.skillAttributes/g).length,1)
})
