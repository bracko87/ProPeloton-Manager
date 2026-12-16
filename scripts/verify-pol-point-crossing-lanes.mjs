import assert from 'node:assert/strict'
import { build } from 'esbuild'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, posix } from 'node:path'
import { pathToFileURL } from 'node:url'

const root = 'src/universal-race-engine/'
const raw = 'https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/'
const pin = (sha, file) => raw + sha + '/' + root + file
const clock = '92de26698126e646f6ecc4ae74455bfc831e66c2'
const lanes = [
  ['direct worker baseline', 'runRaceEngineDirectWorkerPointCrossingV1.ts', pin(clock, 'runRaceEngine.ts')],
  ['local baseline', 'runRaceEngine.ts', pin('40ca4370b570896c79c5eb2b5fc8505c34de1cc2', 'runRaceEngine.ts')],
  ['safe-resume optimized baseline', 'runRaceEngineReplayCpuOptimizedPointCrossingV1.ts', pin('70553d2334f057f796d50a2bfa6ad5fec4da3da2', 'runRaceEngineReplayCpuOptimizedBreakawayTierPilotV1.ts')],
  ['mountain pilot', 'runMountainExperimentalEngineV1.ts', pin(clock, 'runMountainExperimentalEngineV1.ts')],
  ['breakaway pilot', 'runBreakawayExperimentalEngineV1.ts', pin(clock, 'runBreakawayExperimentalEngineV1.ts')],
  ['runner emergency fallback', 'runRaceEngineRunnerFallbackPointCrossingV1.ts', pin('90fc6ce06197f4537b6088d30252b60025f39253','runRaceEngine.ts')],
  ['pass2 emergency fallback', 'runRaceEnginePass2FallbackPointCrossingV1.ts', pin('7e4299371f452e5d1d0a706e48fb083340362d11','runRaceEngine.ts')],
]

// Resolve immutable source dependencies from local Git objects, not from a
// mutable network endpoint. CI checks out full history. No DB or edge calls.
const parse = url => {
  const match = url.match(/^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\/([a-f0-9]{40})\/(.+)$/)
  assert.ok(match, 'Unpinned source: '+url)
  return {sha: match[1], file: match[2]}
}
const pinnedPlugin = {
  name: 'exact-git-pins',
  setup(b) {
    b.onResolve({filter: /^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\//}, a => {
      parse(a.path)
      return {path: a.path, namespace: 'git-pinned'}
    })
    b.onResolve({filter: /^\./, namespace: 'git-pinned'}, a => {
      const {sha,file} = parse(a.importer)
      return {path: raw + sha + '/' + posix.normalize(posix.join(posix.dirname(file),a.path)), namespace:'git-pinned'}
    })
    b.onLoad({filter: /.*/, namespace:'git-pinned'}, a => {
      const {sha,file} = parse(a.path)
      const contents = execFileSync('git',['show',sha+':'+file],{encoding:'utf8',maxBuffer:20*1024*1024})
      return {contents,loader:file.endsWith('.ts')?'ts':'js'}
    })
  }
}
const temp = mkdtempSync(join(tmpdir(),'pol-point-crossing-'))
let bundleIndex = 0
async function load(entry) {
  const outfile = join(temp, 'bundle-'+bundleIndex+++'.mjs')
  await build({entryPoints:[entry],outfile,bundle:true,platform:'node',format:'esm',plugins:[pinnedPlugin],logLevel:'error'})
  return import(pathToFileURL(outfile).href)
}
function inspect(result, input, lane) {
  let checked=0
  for (const battle of result.intermediatePointBattles.battles) {
    if (battle.pointType === 'KOM' && Math.abs(battle.kmFromStart-input.stage.distanceKm)<=0.25) continue
    const plan = result.intermediatePointPlan.points.find(row=>row.pointId===battle.pointId)
    assert.ok(plan,lane+': plan missing')
    const orders = new Map(plan.candidates.filter(c=>c.canCrossPoint).map(c=>[c.riderId,c.crossingGroupOrder]))
    assert.ok([...orders.values()].every(Number.isInteger),lane+': scoring did not consume physical groups')
    const rankOrders=battle.rankings.map(r=>orders.get(r.riderId))
    assert.ok(rankOrders.every(Number.isInteger),lane+': missing rank group')
    assert.ok(rankOrders.every((v,i)=>!i||v>=rankOrders[i-1]),lane+': physical group order inverted')
    const expected=plan.configuredPointsScheme.slice(0,battle.rankings.length)
    assert.equal(battle.totalPointsAwarded,expected.reduce((a,b)=>a+b,0),lane+': award conservation')
    const checkpoint=result.replayTimeline.checkpoints.find(c=>c.checkpointId.endsWith('|replay|point-'+battle.pointId))
    assert.ok(checkpoint,lane+': exact point checkpoint missing')
    const replayGroupOrder=new Map(checkpoint.groups.flatMap((g,i)=>g.riderIds.map(r=>[r,i])))
    // With no incident model, the stored exact marker must agree with the
    // calculated group order. A positive physical gap is never a skill tie.
    const replayRankGroups=battle.rankings.map(r=>replayGroupOrder.get(r.riderId))
    assert.ok(replayRankGroups.every(Number.isInteger),lane+': missing physical replay rider')
    assert.ok(replayRankGroups.every((v,i)=>!i||v>=replayRankGroups[i-1]),lane+': replay crossing order differs')
    const pointEvent=checkpoint.intermediateResults.find(e=>e.pointId===battle.pointId)
    assert.ok(pointEvent,lane+': point event missing')
    assert.deepEqual(pointEvent.rankings.map(r=>[r.riderId,r.rank,r.pointsAwarded]),battle.rankings.map(r=>[r.riderId,r.rank,r.pointsAwarded]),lane+': replay award ledger differs')
    checked++
  }
  assert.ok(checked>0,lane+': no intermediate checkpoints exercised')
  return checked
}
try {
  const fixture = await load(root+'pointCrossingLaneFixture.ts')
  const inputs = [
    fixture.createSuccessfulOpeningEscapeInput(),
    fixture.createExpandedFieldInput(12),
    fixture.createExpandedFieldInput(72),
  ]
  const summaries=[]
  for (const [lane,candidate,pinned] of lanes) {
    const next=await load(root+candidate)
    const previous=await load(pinned)
    let gates=0
    for (const sourceInput of inputs) {
      // The specialist breakaway core deliberately refuses non-allowlisted
      // stage IDs. Use one already-approved flat stage ID with synthetic riders;
      // keep all allowlist checks intact and do not read/write the actual stage.
      const stageId=lane==='breakaway pilot'?'5523cf76-8fd4-4a12-ab28-7f285c9829ff':
        lane==='mountain pilot'?'62c7ca62-b6aa-470f-bf32-0822f64849c0':sourceInput.stage.stageId
      const input={
        ...sourceInput,
        stage:{...sourceInput.stage,stageId,...(lane==='mountain pilot'?{
          terrainType:'mountain',profileType:'climber',finishType:'summit_finish',
          elevationGainM:2400,summitFinish:true,
          terrainPercentages:{flat:20,hilly:25,mountain:55,cobbled:0},
          profilePoints:[{km:0,elevationM:200},{km:35,elevationM:1200},{km:55,elevationM:350},{km:90,elevationM:1300},{km:105,elevationM:800},{km:120,elevationM:2000}],
        }:{})},
        points:sourceInput.points.map(p=>({...p,stageId})),
      }
      global.gc?.()
      const oldStart=performance.now()
      const old=previous.runRaceEngine(input)
      const oldMs=performance.now()-oldStart
      const oldMemory=process.memoryUsage()
      const nextStart=performance.now()
      const result=next.runRaceEngine(input)
      const newMs=performance.now()-nextStart
      const newMemory=process.memoryUsage()
      console.log('PROFILE',JSON.stringify({lane,riders:input.riders.length,oldMs:Math.round(oldMs),newMs:Math.round(newMs),oldHeapMiB:Math.round(oldMemory.heapUsed/1048576),combinedHeapMiB:Math.round(newMemory.heapUsed/1048576),rssMiB:Math.round(newMemory.rss/1048576)}))
      assert.deepEqual(result.roadRaceResolution,old.roadRaceResolution,lane+': upstream race physics changed')
      gates+=inspect(result,input,lane)
    }
    summaries.push({lane,scenarios:inputs.length,gates})
    console.log('PASS',lane,'physical group order, unchanged upstream sporting physics, point totals and replay ledger:',gates,'gates')
  }
  console.log(JSON.stringify({passed:summaries.length,summaries},null,2))
} finally {rmSync(temp,{recursive:true,force:true})}
