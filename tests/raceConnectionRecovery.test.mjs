import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { runInNewContext } from 'node:vm'
import { transformSync } from 'esbuild'

const read = file => readFileSync(new URL('../' + file, import.meta.url), 'utf8')
const source = read('src/lib/supabase.ts')
const racePage = read('src/pages/dashboard/RaceDetailPage.tsx')
const gate = read('src/components/season/CyclingSeasonWindowBoundary.tsx')
const publish = read('.github/workflows/cycling-migration-inspector-netlify-publish.yml')
const origin = 'https://test.invalid'
const liveUrl = origin + '/rest/v1/rpc/get_race_stage_live_state_v1'
const options = (stage = 'stage-a', auth = 'Bearer session-a') => ({
  method: 'POST', headers: { authorization: auth, 'content-type': 'application/json' },
  body: JSON.stringify({ p_stage_id: stage })
})

// Exercise the actual transport functions in isolation; no live credentials or requests.
function transport(browserFetch) {
  const start = source.indexOf('const RETRYABLE_RACE_READ_RPCS')
  const end = source.indexOf('/**\n * raceIdentityAwareFetch', start)
  assert.ok(start >= 0 && end > start)
  const js = transformSync(source.slice(start, end), { loader: 'ts', target: 'es2022' }).code
  return runInNewContext(js + '\n;({fetchWithReadRetry,coalesceLiveStageRead})', {
    SUPABASE_URL: origin, browserFetch, Request, Response, Headers, URL, DOMException,
    setTimeout: fn => { queueMicrotask(fn); return 1 }, clearTimeout: () => {}
  })
}

test('503 and 521 are retried for safe live-state reads only', async () => {
  let calls = 0
  const t = transport(async () => new Response('state', {status: [503,521,200][calls++]}))
  assert.equal((await t.fetchWithReadRetry(liveUrl, options())).status, 200)
  assert.equal(calls, 3)
  calls = 0
  const mutation = transport(async () => { calls++; return new Response('failure',{status:503}) })
  assert.equal((await mutation.fetchWithReadRetry(origin+'/rest/v1/rpc/apply_coin_delta',options())).status,503)
  assert.equal(calls,1)
})

test('coalesces overlapping identical reads but does not cache completed responses or share sessions', async () => {
  let calls = 0
  const t = transport(async (_url, init) => {
    calls++
    return Response.json({ auth: new Headers(init.headers).get('authorization'), stage: JSON.parse(init.body).p_stage_id })
  })
  const results = await Promise.all([
    t.coalesceLiveStageRead(liveUrl, options()), t.coalesceLiveStageRead(liveUrl, options()),
    t.coalesceLiveStageRead(liveUrl, options('stage-b')), t.coalesceLiveStageRead(liveUrl, options('stage-a','Bearer session-b'))
  ])
  const bodies = await Promise.all(results.map(r => r.json()))
  assert.equal(calls,3)
  assert.deepEqual(bodies.map(b=>b.stage),['stage-a','stage-a','stage-b','stage-a'])
  assert.deepEqual(bodies.map(b=>b.auth),['Bearer session-a','Bearer session-a','Bearer session-a','Bearer session-b'])
  await t.coalesceLiveStageRead(liveUrl,options())
  assert.equal(calls,4)
})

test('network rejection clears the coalesced entry and a later read can recover', async () => {
  let calls = 0
  const t = transport(async () => {
    if (++calls <= 5) throw new TypeError('network failure')
    return Response.json({ok:true})
  })
  await assert.rejects(t.coalesceLiveStageRead(liveUrl, options()))
  assert.equal(calls,5)
  assert.equal((await (await t.coalesceLiveStageRead(liveUrl, options())).json()).ok,true)
  assert.equal(calls,6)
})

test('race results retry the original jersey, retain participant identity and show names while assets recover', () => {
  const cell = racePage.slice(racePage.indexOf('function ResultTeamJerseyCell('),racePage.indexOf('function parseDateOnly('))
  assert.ok(cell.includes("useResilientRaceAsset(preferredJerseyUrl ?? '', ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL, true)"))
  assert.ok(cell.includes('onLoad={() => setLoadedJerseyUrl(jerseyUrl)}'))
  assert.ok(cell.includes('!jerseyReady &&'))
  assert.ok(cell.includes('{fallbackSwatch}'))
  assert.ok(cell.includes('{resolvedTeamName}'))
  assert.ok(racePage.includes('participantRecoveryRef.current?.raceId !== currentRaceId'))
  assert.ok(racePage.includes('if (assetsIncomplete) scheduleRetry()'))
  assert.ok(racePage.includes('raceJerseyAssetUrl(old.jersey_url_snapshot, old.logo_url_snapshot) || raceJerseyAssetUrl(team.jersey_url_snapshot, team.logo_url_snapshot)'))
  assert.ok(racePage.includes("window.addEventListener('online', retryAfterReconnect)"))
})

test('authoritative replay recovery validates the race/stage before marking payload synchronized', () => {
  const poll = racePage.slice(racePage.indexOf('async function refreshPersistedLiveReplayState'),racePage.indexOf('const shadowBuild = useMemo<UniversalShadowBuild>'))
  assert.ok(poll.includes('requestInFlight || Date.now() < nextAttemptAt'))
  assert.ok(poll.includes('if (payloadResponse.error)'))
  assert.ok(poll.indexOf('result?.raceId === race.id && result?.stageId === stage.id') < poll.indexOf('visibleResultsPayloadSyncedRef.current = true'))
  assert.ok(poll.includes('setLoadError(null)'))
})

test('unknown initial or locked season status stays fail closed; retained screen blocks interaction; publishing is manual', () => {
  assert.ok(gate.includes('!windowStatus.locked && !windowStatus.restart_locked'))
  assert.ok(gate.includes('node.inert = fetchFailed'))
  assert.ok(gate.includes('overlay.showModal()'))
  assert.ok(gate.includes('onCancel={event => event.preventDefault()}'))
  assert.ok(gate.indexOf('if (!windowStatus || (fetchFailed') < gate.indexOf('if (windowStatus.restart_locked)'))
  assert.ok(gate.indexOf('if (windowStatus.restart_locked)') < gate.indexOf('if (windowStatus.locked)'))
  assert.ok(publish.includes("name: Request linked production build\n        if: github.event_name == 'workflow_dispatch'"))
})

test('logo fields never substitute for jersey artwork and source transitions are reset before paint', () => {
  const section=(start,end)=>{const a=racePage.indexOf(start),b=racePage.indexOf(end,a);assert.ok(a>=0&&b>a);return racePage.slice(a,b)}
  const fixture = [
    section('function raceJerseyAssetUrl(', 'function normalizeResultTeamLookupName('),
    section('const TEAM_JERSEY_FIELD_KEYS = [','const TEAM_LOGO_STORAGE_BUCKETS = ['),
    section('function getTeamJerseyUrlFromRecord(', 'function getRaceParticipantTeamLogoUrl('),
    'function getRecord(x){return x&&typeof x==="object"&&!Array.isArray(x)?x:{}}',
    'function getStringField(x,keys){return keys.map(k=>x[k]).find(v=>typeof v==="string")??null}',
    'function getLogoStringFromUnknown(x){return typeof x==="string"?x:null}',
    'function normalizeTeamLogoUrl(x){return x?.trim()||null}',
    'function getCurrentClubLogoUrlFromRecord(x){return x.logo_url||x.image_url||null}',
    'function getGenericTeamJerseyDataUrl(){return null}'
  ].join('\n')
  const js=transformSync(fixture,{loader:'ts',target:'es2022'}).code
  const {raceJerseyAssetUrl:filter,getTeamJerseyUrlFromRecord:resolve}=runInNewContext(js+'\n;({raceJerseyAssetUrl,getTeamJerseyUrlFromRecord})')
  const logo='https://test.invalid/storage/v1/object/public/Admin%20Staff/AI%20Teams%20Logo/team.png'
  const crest='https://test.invalid/custom.png'
  const kit='https://test.invalid/storage/v1/object/public/club-logos/user/jerseys/team/final.png'
  assert.equal(filter(logo),null)
  assert.equal(filter(crest,crest),null)
  assert.equal(filter(kit),kit)
  assert.equal(resolve({image_url:crest}),null)
  assert.equal(resolve({jersey_url:logo}),null)
  assert.equal(resolve({jersey_url:crest,logo_url:crest}),null)
  assert.equal(resolve({jersey_url:kit,logo_url:crest}),kit)
  assert.equal(resolve({config:{mode:'image_url',imageSrc:kit},logo_url:crest}),kit)
  assert.equal(resolve({image_url:kit},true),kit)
  assert.equal(resolve({metadata:{image_url:crest}}),null)
  assert.match(racePage,/useLayoutEffect\(\(\) => \{\s*retryCountRef.current = 0/)
  assert.match(racePage,/key=\{jerseyUrl\}/)
  assert.match(racePage,/key=\{imageUrl\}/)
})
