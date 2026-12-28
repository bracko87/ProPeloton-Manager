// Fail closed if any production race execution path drifts to an old primary engine.
// The accepted emergency fallback is intentionally pinned separately; it is
// classified as degraded and must never pass summit-finish acceptance.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = process.cwd()
const RELEASE_SHA = '878aa8ae0db95d97fa5385513d2c1394e3a791a2'
const DIRECT_POINT_CROSSING_SHA = 'f86091cd650f33c1cacb8e62eb8953bafd4f9f27'
// Verified compact equipment adapter backport; pass1 retains the original input pin.
const EQUIPMENT_INPUT_SHA = '38c7635fd9727b85aee1b1d843cd14963a2a0885'
const CLOCK_SHA = '92de26698126e646f6ecc4ae74455bfc831e66c2'
// Stage selection was independently released and deliberately pins its own reviewed SHA.
const SELECTOR_SHA = '7bb8cffa1631077d893f60ae0d10bbde3803b751'
const prefix = 'https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/'
const workers = new Map([
  ['universal-race-stage-runner', [
    'runRaceEngine.ts',
    'runSelectedRaceEngineV1.ts',
    'buildProductionRaceInputScenarioV1.ts',
    'buildProductionRaceOutput.ts',
  ]],
  ['universal-race-stage-pass1-resume', [
    'buildProductionRaceInputScenarioV1.ts',
  ]],
  ['universal-race-stage-pass2-resume', [
    'runRaceEngine.ts',
    'runSelectedRaceEngineV1.ts',
    'buildProductionRaceInput.ts',
    'buildProductionRaceOutput.ts',
  ]],
  ['universal-race-stage-safe-resume', [
    'runRaceEngine.ts',
    'runSelectedRaceEngineV1.ts',
    'buildProductionRaceInput.ts',
    'buildProductionRaceOutput.ts',
  ]],
])

for (const [name, requiredPrimaryModules] of workers) {
  const source = readFileSync(
    join(ROOT, 'supabase/functions', name, 'index.ts'), 'utf8',
  )
  assert.ok(
    source.includes(`const SOURCE_COMMIT = "${name === 'universal-race-stage-runner' || name === 'universal-race-stage-pass2-resume' ? DIRECT_POINT_CROSSING_SHA : RELEASE_SHA}"`),
    `${name}: source metadata does not match the summit release`,
  )
  for (const moduleName of requiredPrimaryModules) {
    const primaryName = moduleName === 'buildProductionRaceInputScenarioV1.ts'
      ? 'buildScenarioProductionUniversalRaceEngineInput'
      : moduleName === 'buildProductionRaceInput.ts'
        ? 'buildProductionUniversalRaceEngineInput as buildBaseInput'
        : moduleName === 'runSelectedRaceEngineV1.ts'
          ? (name === 'universal-race-stage-safe-resume' ? 'getSelectedRaceEngineModuleV1' : 'runSelectedRaceEngineV1')
        : moduleName === 'buildProductionRaceOutput.ts'
          ? 'buildProductionUniversalRaceOutput'
          : 'runRaceEngine'
    const lines = source.split('\n')
    const primarySha = moduleName === 'runSelectedRaceEngineV1.ts'
      ? (name === 'universal-race-stage-safe-resume' ? RELEASE_SHA : SELECTOR_SHA)
      : (name !== 'universal-race-stage-pass1-resume' && (moduleName === 'buildProductionRaceInput.ts' || moduleName === 'buildProductionRaceInputScenarioV1.ts'))
        ? EQUIPMENT_INPUT_SHA
        : RELEASE_SHA
    const primaryUrl = `${prefix}${primarySha}/src/universal-race-engine/${moduleName}`
    assert.ok(
      lines.some((line) => line.includes(primaryUrl)) &&
      source.includes(primaryName),
      `${name}: missing pinned primary module ${moduleName}`,
    )
  }
  if (name === 'universal-race-stage-safe-resume') {
    assert.ok(source.includes('selectMountainEngineLaneV1') && source.includes('isBreakawayOfficialPilotStageV1'), 'Safe Resume must dispatch the complete three-way stage selector')
    assert.ok(source.includes(`const PROSPECTIVE_CLOCK_SOURCE_COMMIT = "${CLOCK_SHA}";`), 'Safe Resume must select new clock prospectively')
    // One imported baseline is a source-verified 92de copy, replacing a
    // duplicate large module. Exactly one safe replay lookup is optimized.
    assert.ok(source.includes(`${prefix}70553d2334f057f796d50a2bfa6ad5fec4da3da2/src/universal-race-engine/runRaceEngineReplayCpuOptimizedBreakawayTierPilotV1.ts`), 'Missing frozen physics-equivalent CPU-optimized baseline')
    for (const file of ['runMountainExperimentalEngineV1.ts', 'runBreakawayExperimentalEngineV1.ts']) {
      assert.ok(source.includes(`${prefix}${CLOCK_SHA}/src/universal-race-engine/${file}`), 'Safe Resume missing new clock source: '+file)
    }
  }
  if (name === 'universal-race-stage-pass2-resume') {
    assert.ok(source.includes(`${prefix}${DIRECT_POINT_CROSSING_SHA}/src/universal-race-engine/runRaceEnginePass2FallbackPointCrossingV1.ts`), 'Missing exact pass2 scoring fork')
    assert.ok(source.includes('38fec7814395d77331ae255d1b9203edba0142c7'), 'legacy fallback adapter changed')
  }
  if (name === 'universal-race-stage-runner') {
    assert.ok(source.includes(`${prefix}${DIRECT_POINT_CROSSING_SHA}/src/universal-race-engine/runRaceEngineRunnerFallbackPointCrossingV1.ts`), 'Missing exact runner scoring fork')
    assert.ok(source.includes('90fc6ce06197f4537b6088d30252b60025f39253'), 'legacy fallback adapter changed')
  }
  if (name === 'universal-race-stage-runner' || name === 'universal-race-stage-pass2-resume') {
    for (const file of ['runRaceEngineDirectWorkerPointCrossingV1.ts', 'runMountainExperimentalEngineV1.ts', 'runBreakawayExperimentalEngineV1.ts']) {
      assert.ok(source.includes(`${prefix}${DIRECT_POINT_CROSSING_SHA}/src/universal-race-engine/${file}`), `${name}: missing exact point crossing source in ${file}`)
    }
  }
  console.log(`PASS ${name}: pinned primary provenance and prospective clock source`)
}

const inputBuilder = readFileSync(
  join(ROOT, 'src/universal-race-engine/buildProductionRaceInput.ts'), 'utf8',
)
assert.match(inputBuilder, /summitFinishSelectivityV1:/)
assert.match(inputBuilder, /terrainType === 'mountain'/)
const engine = readFileSync(join(ROOT, 'src/universal-race-engine/runRaceEngine.ts'), 'utf8')
assert.match(engine, /frontSummitDetachedByRiderId/)
assert.match(engine, /allowTransitiveMerging/)
console.log('PASS accepted summit flag and physical finish-group implementation exist')

// This verifies repository source only. After actual Supabase deployment, inspect
// each deployed function source/version; passing this script alone is not release proof.
