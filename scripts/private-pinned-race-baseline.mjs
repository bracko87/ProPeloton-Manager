// Private local-only reproduction of the pinned direct production worker.
import { build } from 'esbuild'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { posix } from 'node:path'
const safe = process.argv.includes('--safe-resume-core')
const worker = safe ? '10aa4634882d0c8619a65c03595b960bde1c3996' : 'f86091cd650f33c1cacb8e62eb8953bafd4f9f27'
const dependency = '92de26698126e646f6ecc4ae74455bfc831e66c2'
const allowed = new Set([worker, dependency])
const snapshot = process.env.PPM_PRIVATE_RACE_SNAPSHOT
if (!snapshot) throw new Error('Set PPM_PRIVATE_RACE_SNAPSHOT to a private local JSON file')
const entry = worker + ':src/universal-race-engine/' + (safe ? 'runRaceEngineReplayCpuOptimizedPointCrossingV1.ts' : 'runRaceEngineDirectWorkerPointCrossingV1.ts')
const candidate = process.argv.includes('--mountain-candidate')
if (candidate && (!safe || !process.argv.includes('--safe-phase-diagnostic'))) throw new Error('Candidate requires safe phase diagnostic')
const finishAudit = process.argv.includes('--finish-audit')
if (finishAudit && (!safe || !process.argv.includes('--safe-phase-diagnostic'))) throw new Error('Finish audit requires safe phase diagnostic')
const energyCandidate = process.argv.includes('--mountain-energy-candidate')
if (energyCandidate && !candidate) throw new Error('Energy experiment requires mountain candidate')
const loaded = new Set()
function applyEnergyCandidate(source) {
  const before = "          1 +\n            (50 - clamp(rider.climbing, 1, 100)) *\n              climbSkillCoefficient,\n          0.93,\n          1.1,"
  const after = "          1 +\n            (50 - clamp(rider.climbing, 1, 100)) *\n              climbSkillCoefficient +\n            Math.max(0, 80 - clamp(rider.climbing, 1, 100)) * (0.004 + climbGradientPressure * 0.004) +\n            Math.max(0, 80 - endurance) * (0.002 + climbGradientPressure * 0.002),\n          0.93,\n          1.18,"
  if (source.split(before).length !== 2) throw new Error('Energy patch guard failed')
  return source.replace(before, after)
}
function applyCandidate(source) {
  const changes = [
    ["Math.max(0, 60 - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          (input.stage.terrainType === 'hilly' ? 0.16 : 0.24)", "Math.max(0, (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 70 : 60) - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 0.32 : input.stage.terrainType === 'hilly' ? 0.16 : 0.24)"],
    ["effort.hardness *\n          0.045\n        const holdScore", "effort.hardness *\n          (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 0.09 : 0.045)\n        const holdScore"],
    [": clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore", ": input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish'\n          ? clamp(7.5 - effort.hardness * 5, 2.5, 7.5)\n          : clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore"]
  ]
  for (const [before, after] of changes) {
    if (source.split(before).length !== 2) throw new Error('Candidate patch guard failed')
    source = source.replace(before, after)
  }
  return source
}

const bundle = await build({
  stdin: { contents: 'export * from "pinned-entry";', resolveDir: process.cwd(), loader: 'ts' },
  bundle: true, write: false, platform: 'node', format: 'esm',
  plugins: [{ name: 'immutable-git-source', setup(b) {
    b.onResolve({filter: /.*/}, args => {
      if (args.path === 'pinned-entry') return {path: entry, namespace: 'pinned'}
      if (args.namespace !== 'pinned') return
      const remote = /^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\/([a-f0-9]{40})\/(.+)$/.exec(args.path)
      let rev, file
      if (remote) [, rev, file] = remote
      else if (args.path.startsWith('./') || args.path.startsWith('../')) {
        const colon = args.importer.indexOf(':')
        rev = args.importer.slice(0, colon)
        file = posix.normalize(posix.join(posix.dirname(args.importer.slice(colon + 1)), args.path))
      } else throw new Error('Unexpected dependency: ' + args.path)
      if (!allowed.has(rev) || !file.startsWith('src/universal-race-engine/') || !file.endsWith('.ts')) throw new Error('Unapproved source: ' + rev + ':' + file)
      return {path: rev + ':' + file, namespace: 'pinned'}
    })
    b.onLoad({filter: /.*/, namespace: 'pinned'}, args => {
      const contents = execFileSync('git', ['show', args.path], {encoding:'utf8', maxBuffer: 32*1024*1024})
      loaded.add(args.path)
      return {contents: candidate && args.path === entry ? (energyCandidate ? applyEnergyCandidate(applyCandidate(contents)) : applyCandidate(contents)) : contents, loader:'ts'}
    })
  }}]
})
console.log('PINNED_SOURCES', JSON.stringify([...loaded].sort()))
const input = JSON.parse(readFileSync(snapshot, 'utf8'))
if (input.stage?.terrainType !== 'mountain' || input.stage?.finishType !== 'flat_finish') throw new Error('Unexpected stage type')
const module = await import('data:text/javascript;base64,' + Buffer.from(bundle.outputFiles[0].text).toString('base64'))
if (process.argv.includes('--safe-phase-diagnostic')) {
  if (!safe) throw new Error('Requires --safe-resume-core and the calculation input snapshot')
  const c = module
  const seedCount = Number(process.env.PPM_PRIVATE_SEED_COUNT || '1')
  if (!Number.isInteger(seedCount) || seedCount < 1 || seedCount > 100) throw new Error('Seed count must be 1–100')
  const originalSeed = input.engine.deterministicSeed
  const summaries = []
  for (let seedIndex=0; seedIndex<seedCount; seedIndex++) {
  input.engine.deterministicSeed = seedIndex === 0 ? originalSeed : originalSeed + ':private-benchmark:' + seedIndex
  const readiness = c.calculateAllRiderReadiness(input.riders)
  const classification = c.classifyStage(input.stage)
  const difficulty = c.calculateDifficulty(input, c.analyzeTerrain(input.stage))
  const suitability = c.calculateRiderSuitabilityScores(input, readiness, c.calculateStageSkillModel(input.stage))
  const commands = c.buildRoadCommandResolution(input, readiness)
  const p1 = c.resolveRoadPhase1Opening(input, readiness, commands)
  const p2 = c.resolveRoadPhase2Development(input, readiness, suitability, commands, p1)
  const p3 = c.resolveRoadPhase3Decisive(input, readiness, suitability, commands, p2)
  const road = c.resolveRoadPhase4Finish(input, readiness, suitability, commands, p3)
  const plan = c.buildUniversalIntermediatePointPlan(input, commands, road)
  const battles = c.buildUniversalIntermediatePointBattles(input, readiness, road, plan)
  const finalization = c.buildUniversalIntermediatePointFinalization(input, readiness, commands, plan, battles)
  const grouping = c.buildUniversalPhase5GroupingSummary(input, difficulty, readiness, suitability, road)
  const finish = c.resolveUniversalFinishResolution({input, stageClassification:classification, riderReadiness:readiness, riderSuitability:suitability, roadCommandResolution:commands, roadRaceResolution:road, groupAndTimeResolution:grouping})
  if (seedCount === 1) console.log('PRIVATE_PROVISIONAL_FINISH', JSON.stringify({official:false, candidate, energyCandidate, leadingGroup:finish.classification.filter(r=>r.status==='finished' && r.gapSeconds===0).length, classification:finish.classification.map(r=>({riderId:r.riderId,rank:r.rank,gapSeconds:r.gapSeconds,status:r.status}))}))
  if (finishAudit && seedCount === 1) {
    const contexts = new Map(finish.riderContexts.map(r=>[r.riderId,r]))
    const riders = new Map(input.riders.map(r=>[r.riderId,r]))
    console.log('PRIVATE_FINISH_AUDIT', JSON.stringify({mode:finish.finishMode, candidate, energyCandidate, rows:finish.classification.filter(r=>r.status==='finished' && r.gapSeconds===0).map(r=>{
      const x=contexts.get(r.riderId), rider=riders.get(r.riderId)
      return {riderId:r.riderId,rank:r.rank,teamId:r.teamId,sprint:rider?.sprint,climbing:rider?.climbing,endurance:rider?.endurance,fatigue:rider?.fatigueBeforeStage,energy:x?.remainingEnergy,phase4Rank:x?.phase4FinishRank,phase4Score:x?.phase4FinishScore,command:x?.phase4Command,finishScore:r.finishScore,components:r.components}
    })}))
  }
  const replay = c.buildUniversalReplayTimeline(input, readiness, commands, road, battles, finalization, grouping, finish, groupsAtKm => {
    const p = c.buildUniversalIntermediatePointPlan(input, commands, road, groupsAtKm)
    const b = c.buildUniversalIntermediatePointBattles(input, readiness, road, p)
    return {battles:b,finalization:c.buildUniversalIntermediatePointFinalization(input, readiness, commands, p, b)}
  })
  if (seedCount === 1) console.log('PRIVATE_BASE_REPLAY', JSON.stringify({checkpoints:replay.checkpoints.length, validated:false, finalizationComplete:false}))
  if (process.argv.includes('--final-replay-diagnostic')) {
    if (seedCount !== 1 || energyCandidate) throw new Error('Final diagnostic requires one seed and no energy experiment')
    const sourcePath = process.env.PPM_PRIVATE_SOURCE_SNAPSHOT
    if (!sourcePath) throw new Error('Set PPM_PRIVATE_SOURCE_SNAPSHOT to the original source input')
    const sourceInput = JSON.parse(readFileSync(sourcePath,'utf8'))
    if (sourceInput.stage.stageId !== input.stage.stageId || sourceInput.engine.deterministicSeed !== input.engine.deterministicSeed) throw new Error('Source snapshot mismatch')
    const phase9 = c.buildUniversalPhase9ModifierSummary(sourceInput)
    const incidents = c.resolveUniversalPhase10Incidents({input,sourceInput,phase9,riderReadiness:readiness,roadCommandResolution:commands,baseFinishResolution:finish,baseReplayTimeline:replay})
    const correctedBattles = c.reconcileFinishLineIntermediatePointBattlesV1(input,battles,incidents.finishResolution)
    const correctedFinalization = c.buildUniversalIntermediatePointFinalization(input,readiness,commands,plan,correctedBattles)
    const finalReplay = c.reconcileReplayTimelineIntermediatePointsV1(incidents.replayTimeline,correctedFinalization)
    const sync = c.buildUniversalReplaySynchronizationSummary(input,readiness,commands,correctedFinalization,grouping,incidents.finishResolution,incidents.summary,finalReplay,road)
    const policy = c.classifyUniversalReplaySynchronizationForPublication(sync)
    console.log('PRIVATE_FINAL_REPLAY_DIAGNOSTIC',JSON.stringify({candidate,synchronized:sync.synchronized,blockingIssues:policy.blockingIssues,checkpoints:finalReplay.checkpoints.length,workerNormalizationReproduced:false,official:false}))
    if (!sync.synchronized) process.exitCode=1
  }
  const riderMap = new Map(input.riders.map(r=>[r.riderId,r]))
  const leaders = finish.classification.filter(r=>r.status==='finished' && r.gapSeconds===0)
  const winner = riderMap.get(finish.classification.find(r=>r.rank===1)?.riderId)
  const row = {seedIndex,leadingGroup:leaders.length,weakClimbers:leaders.filter(r=>riderMap.get(r.riderId)?.climbing<70).length,strongClimbers:leaders.filter(r=>riderMap.get(r.riderId)?.climbing>=80).length,winnerClimbing:winner?.climbing,winnerSprint:winner?.sprint,winnerRole:winner?.riderType ?? winner?.role ?? null,checkpoints:replay.checkpoints.length}
  summaries.push(row)
  if (seedCount>1 && (seedIndex+1)%10===0) console.log('PRIVATE_BENCHMARK_PROGRESS', seedIndex+1)
  }
  if (seedCount>1) console.log('PRIVATE_BENCHMARK',JSON.stringify({candidate,energyCandidate,seedCount,validated:false,rows:summaries}))
  process.exit(process.exitCode || 0)
}
let result
try { result = module.runRaceEngine(input) } catch (error) {
  console.error('PRIVATE_RACE_ERROR', error instanceof Error ? error.message : String(error))
  process.exit(1)
}
if (!result.replaySynchronization.synchronized) throw new Error('Replay not synchronized')
const finish = result.finishResolution.classification
console.log('PRIVATE_RACE_SUMMARY ' + JSON.stringify({riders:input.riders.length, leadingGroup:finish.filter(r=>r.status==='finished' && r.gapSeconds===0).length, classification:finish.map(r=>({riderId:r.riderId,rank:r.rank,gapSeconds:r.gapSeconds,status:r.status}))}))
