// Run with the pinned engine loader and a private Stage 4 source snapshot.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const path = process.env.PPM_PRIVATE_SOURCE_SNAPSHOT
assert.ok(path, 'Set PPM_PRIVATE_SOURCE_SNAPSHOT to the Coffee Stage 4 source JSON')
for (const variant of ['Direct', 'SafeResume']) {
  const { runRaceEngine } = await import(
    '../src/universal-race-engine/runMountainRebalance' + variant + 'V1.ts'
  )
  const input = JSON.parse(readFileSync(path, 'utf8'))
  assert.equal(input.stage.terrainType, 'mountain')
  assert.equal(input.stage.finishType, 'flat_finish')
  const result = runRaceEngine(input)
  assert.equal(result.replaySynchronization.synchronized, true)
  assert.ok(result.replayTimeline.checkpoints.length > 0)
  console.log('PASS', variant, 'strict replay synchronization')
}
