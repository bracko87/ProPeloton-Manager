import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const sha = '92de26698126e646f6ecc4ae74455bfc831e66c2'
const url = (file) => `https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/${sha}/src/universal-race-engine/${file}`
const directPin = 'f86091cd650f33c1cacb8e62eb8953bafd4f9f27'
const directUrl = (file) => `https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/${directPin}/src/universal-race-engine/${file}`
const read = (slug) => readFileSync(`supabase/functions/${slug}/index.ts`, 'utf8')
const runner = read('universal-race-stage-runner')
const pass2 = read('universal-race-stage-pass2-resume')
const safe = read('universal-race-stage-safe-resume')
const pass1 = read('universal-race-stage-pass1-resume')

for (const [name, source] of [['runner', runner], ['pass2', pass2]]) {
  assert.ok(source.includes(directUrl('runRaceEngineDirectWorkerPointCrossingV1.ts')))
  assert.ok(source.includes(directUrl('runMountainExperimentalEngineV1.ts')))
  assert.ok(source.includes(directUrl('runBreakawayExperimentalEngineV1.ts')))
  assert.ok(source.includes(`const SOURCE_COMMIT = "${directPin}";`))
  assert.ok(source.includes(`const FLAT_BASELINE_SOURCE_COMMIT = "${directPin}";`))
  assert.ok(source.includes(`const MOUNTAIN_PILOT_SOURCE_COMMIT = "${directPin}";`))
  assert.ok(source.includes(directUrl(name === 'runner' ? 'runRaceEngineRunnerFallbackPointCrossingV1.ts' : 'runRaceEnginePass2FallbackPointCrossingV1.ts')))
  assert.ok(source.includes(`const FALLBACK_SOURCE_COMMIT = "${directPin}";`))
  assert.match(source, name === 'runner'
    ? /Mandatory Breakaway V1 pilot cannot publish baseline fallback/
    : /Mandatory Breakaway V1 pilot cannot use sporting fallback/)
  assert.match(source, /Breakaway V1 replay synchronization failed: refusing degraded official publication/)
  assert.ok(source.includes('7bb8cffa1631077d893f60ae0d10bbde3803b751/src/universal-race-engine/runSelectedRaceEngineV1.ts'))
  console.log('PASS', name, 'prospective clock-fix engine pin and fallback guard')
}
// The frozen 92de baseline is now replaced by a source-verified, identical
// physical engine with only a bounded replay-lookup optimization.
assert.ok(safe.includes('70553d2334f057f796d50a2bfa6ad5fec4da3da2/src/universal-race-engine/runRaceEngineReplayCpuOptimizedBreakawayTierPilotV1.ts'))
assert.ok(safe.includes('import * as clockFixedFlatBaselineCore from'))
for (const file of ['runMountainExperimentalEngineV1.ts', 'runBreakawayExperimentalEngineV1.ts']) {
  assert.ok(safe.includes(url(file)))
}
assert.ok(safe.includes(`const PROSPECTIVE_CLOCK_SOURCE_COMMIT = "${sha}";`))
// New baseline runs use the physical-point fork; older checkpoints keep their
// immutable clock pin and original lane. New specialist stages use their own corrected pin.
const pointCrossingSha = '10aa4634882d0c8619a65c03595b960bde1c3996'
assert.ok(safe.includes(`const POINT_CROSSING_SOURCE_COMMIT = "${pointCrossingSha}";`))
assert.ok(safe.includes(`${pointCrossingSha}/src/universal-race-engine/runRaceEngineReplayCpuOptimizedPointCrossingV1.ts`))
assert.match(safe, /savedEngineSourceCommit === POINT_CROSSING_SOURCE_COMMIT\s*\? pointCrossingBaselineCore\s*:\s*savedEngineSourceCommit === PROSPECTIVE_CLOCK_SOURCE_COMMIT/)
assert.match(safe, /const effectiveSourceCommit = step === 0\s*\? engineLaneV1 === "baseline_universal" \? POINT_CROSSING_SOURCE_COMMIT : PILOT_POINT_CROSSING_SOURCE_COMMIT\s*:\s*text\(checkpoint\.selectedEngineSourceCommit\)/)
assert.match(safe, /usePhysicalPointCrossings=effectiveSourceCommit===POINT_CROSSING_SOURCE_COMMIT \|\| effectiveSourceCommit===PILOT_POINT_CROSSING_SOURCE_COMMIT/)
assert.match(safe, /\(selectedCore as typeof pointCrossingBaselineCore\)\.buildUniversalIntermediatePointPlan\([^;]+groupsAtKm\)/)
assert.match(safe, /provisionalIntermediatePointBattles:correctedPointBattles/)
assert.match(safe, /provisionalIntermediatePointFinalization:correctedPointFinalization/)
// Historical in-flight stages must continue on their original, immutable engine.
for (const oldSha of [
  '8db593c61bfe0193d281a116a0028d47b54dfee7',
  'ef5f0d4f2a91be80834140fbda977b5da614908b',
  '726682eaf58385c4d60a9b664d2b9696b8cfc1a0',
]) assert.ok(safe.includes(oldSha), `Missing historical safe-resume pin ${oldSha}`)
assert.match(safe, /savedEngineSourceCommit === FLAT_BASELINE_SOURCE_COMMIT/)
assert.match(safe, /savedEngineSourceCommit === OPTIMIZED_MOUNTAIN_SOURCE_COMMIT/)
assert.match(safe, /savedEngineSourceCommit === CALIBRATED_ROAD_SOURCE_COMMIT/)
assert.ok(safe.includes('PILOT_POINT_CROSSING_SOURCE_COMMIT, PROSPECTIVE_CLOCK_SOURCE_COMMIT, OPTIMIZED_MOUNTAIN_SOURCE_COMMIT, PREVIOUS_OPTIMIZED_MOUNTAIN_SOURCE_COMMIT'))
assert.ok(safe.includes('CALIBRATED_ROAD_SOURCE_COMMIT, PROSPECTIVE_CLOCK_SOURCE_COMMIT, PILOT_POINT_CROSSING_SOURCE_COMMIT'))
assert.ok(pass1.includes('878aa8ae0db95d97fa5385513d2c1394e3a791a2/src/universal-race-engine/buildProductionRaceInputScenarioV1.ts'))
const pilotCrossingSha = '8decec6c4b7d1faf8045933a8086d2d27f8f38f3'
assert.ok(safe.includes(`const PILOT_POINT_CROSSING_SOURCE_COMMIT = "${pilotCrossingSha}";`))
for (const [core,file] of [['pointCrossingMountainCore','runMountainExperimentalEngineV1.ts'],['pointCrossingBreakawayCore','runBreakawayExperimentalEngineV1.ts']]) {
  assert.ok(safe.includes(`import * as ${core} from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/${pilotCrossingSha}/src/universal-race-engine/${file}";`))
}
assert.match(safe, /savedEngineSourceCommit === PILOT_POINT_CROSSING_SOURCE_COMMIT && engineLaneV1 === "baseline_universal"/)
assert.match(safe, /selectedCore=savedEngineSourceCommit === PILOT_POINT_CROSSING_SOURCE_COMMIT\s*\? \(engineLaneV1 === "experimental_breakaway_v1" \? pointCrossingBreakawayCore : pointCrossingMountainCore\)/)
assert.match(safe, /physicalPointCrossingSourceCommit:effectiveSourceCommit/)
console.log('PASS safe-resume prospective-only switch, historical recovery, pass1 unchanged')
