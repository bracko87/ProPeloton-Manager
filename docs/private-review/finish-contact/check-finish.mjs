// Offline review only. Apply finish.patch in an isolated worktree first.
// Run from repository root with Node 24. No race data or remote imports required.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { runInNewContext } from 'node:vm'

for (const variant of ['Direct','SafeResume']) {
  const file = 'src/universal-race-engine/runMountainRebalance'+variant+'V1.ts'
  const source = readFileSync(file, 'utf8')
  const body = source.match(/function canContestMountainFinish\([\s\S]*?\n\}/)?.[0]
  assert.ok(body, 'Apply finish.patch first')
  assert.equal(source.match(/canContestMountainFinish\(/g).length, 3)
  const check = runInNewContext(stripTypeScriptTypes(body)+'\ncanContestMountainFinish')
  const stage = {stageFormat:'road_race', terrainType:'mountain', finishType:'flat_finish',
    summitFinish:false, distanceKm:120}
  const selection = {riderId:'a', finishEligibilityReason:'too_far_behind_after_selection'}
  const front = {riderId:'a', finalGroupCode:'winning_group', finalGapSeconds:0,
    energyAtFinish:60, contactLossKm:null, contactLossRejoinKm:null}
  assert.equal(check(stage,selection,front),true)
  assert.equal(check(stage,selection,{...front,contactLossKm:90,contactLossRejoinKm:110}),true)
  for (const change of [{riderId:'b'},{finalGroupCode:'front_chase_group'},
    {finalGapSeconds:1},{energyAtFinish:4},{contactLossKm:90},
    {contactLossKm:90,contactLossRejoinKm:89},{contactLossKm:90,contactLossRejoinKm:121}])
    assert.equal(check(stage,selection,{...front,...change}),false)
  for (const reason of ['rider_unavailable','energy_depleted','dropped_by_decisive_terrain'])
    assert.equal(check(stage,{...selection,finishEligibilityReason:reason},front),false)
  for (const change of [{terrainType:'hilly'},{terrainType:'flat'},{terrainType:'cobbled'},
    {summitFinish:true},{finishType:'summit_finish'},{stageFormat:'itt'},{stageFormat:'ttt'}])
    assert.equal(check({...stage,...change},selection,front),false)
  assert.equal(check(stage,undefined,front),false)
  assert.equal(check(stage,selection,undefined),false)
  console.log('PASS',variant,'21 finish eligibility cases')
}
