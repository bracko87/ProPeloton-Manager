import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { transformSync } from 'esbuild'

const read = p => readFileSync(new URL('../' + p, import.meta.url), 'utf8')
const api = read('src/pages/dashboard/race-preparation/racePreparationApi.ts')
const page = read('src/pages/dashboard/RacePreparation.tsx')
// Execute the actual pending eligibility predicate with the canonical date helpers.
const start = api.indexOf('function isPendingRaceApplication(')
const end = api.indexOf('export async function loadRacePreparationEntries(', start)
const code = transformSync(api.slice(start, end), {loader: 'ts'}).code
const isPending = new Function('asRecord','toDateOnly',code+'\nreturn isPendingRaceApplication')(
  x => x && typeof x === 'object' ? x : {},
  x => typeof x === 'string' ? x.slice(0,10) : null,
)
const row = (entry_status, status='scheduled', start_date='2000-01-19', metadata={}) => ({entry_status,race:{status,start_date,metadata}})
test('only unresolved upcoming applications qualify; accepted and terminal entries are excluded', () => {
  assert.equal(isPending(row('applied'), '2000-01-16'), true)
  for(const status of ['accepted','declined','withdrawn','missed_startlist','cancelled']) assert.equal(isPending(row(status), '2000-01-16'), false)
  for(const status of ['completed','cancelled','weather_cancelled','active','archived']) assert.equal(isPending(row('applied',status), '2000-01-16'), false)
  assert.equal(isPending(row('applied','scheduled','2000-01-10'), '2000-01-16'), false)
  assert.equal(isPending(row('applied','scheduled','2000-01-19',{forward_only_terminal_closure:true}), '2000-01-16'), false)
})
test('same club-scoped read returns distinct accepted/pending entries, with preparations fetched only for accepted entries',()=>{
  assert.match(api, /\.eq\("club_id", clubId\)\s*\.in\("status", \["accepted", "applied"\]\)/)
  assert.match(api, /\.in\("race_id", acceptedRaceIds\)/)
  assert.match(api, /accepted: rows.filter\(row => row.entry_status === "accepted"\)/)
  assert.match(api, /pending: rows.filter\(row => isPendingRaceApplication/)
})
test('pending-only teams still see pending entries, and selection is restricted to accepted races',()=>{
  assert.match(page, /setPendingRaces\(pending\);/)
  assert.match(page, /acceptedRaces.length === 0 && pendingRaces.length === 0/)
  assert.match(page, /acceptedRaces.some\(row => row.race_id === raceIdToSelect && row.entry_status === "accepted"\)/)
  const pending = page.split('{pendingRaces.length > 0 && (')[1].split('function getStageHeaderProfileKind')[0]
  assert.match(pending, /<button type="button" disabled/)
  assert.doesNotMatch(pending, /onClick=|onPrepareRace\(|onOpenStages\(/)
  assert.ok(page.indexOf('{acceptedRaces.map') < page.indexOf('{pendingRaces.length > 0 && ('))
})
test('pending race strings exist in all eight languages',()=>{
  for(const lang of ['en','de','es','fr','it','hr','sr-Latn','ru']){
    const labels=JSON.parse(read('src/i18n/locales/'+lang+'/racePreparation.json')).accepted
    for(const key of ['pendingTitle','pendingDescription','awaitingConfirmation']) assert.ok(labels[key]?.trim(),lang+': '+key)
  }
})
