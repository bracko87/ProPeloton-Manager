import { readFileSync, writeFileSync } from 'node:fs'
import { describe, it, expect } from 'vitest'
import { buildProductionUniversalRaceEngineInput, type ProductionUniversalRaceSources } from './buildProductionRaceInput.ts'
import { buildProductionUniversalRaceOutput } from './buildProductionRaceOutput.ts'
import { runRaceEngine } from './runRaceEngine.ts'

// Only run with the synthetic PostgreSQL export. The production engine itself is unchanged.
const fixturePath = process.env.REGISTRATION_V2_ENGINE_FIXTURE
describe('registration v2 finalized roster to physical race engine', () => {
  it.skipIf(!fixturePath)('runs the actual finalized database roster through a complete offline stage', () => {
    const source = JSON.parse(readFileSync(fixturePath!, 'utf8')) as ProductionUniversalRaceSources
    const input = buildProductionUniversalRaceEngineInput(source)
    expect(input.teams).toHaveLength(5)
    expect(input.riders).toHaveLength(10)
    expect(new Set(input.riders.map(r => r.riderId))).toEqual(new Set(source.participantRiders.map(r => r.rider_id)))
    const result = runRaceEngine(input)
    expect(result.finishResolution.complete).toBe(true)
    const output = buildProductionUniversalRaceOutput(input, result)
    expect(output.publication.stageResults).toHaveLength(10)
    expect(output.applicationManifest.readyForApplication).toBe(true)
    expect(output.verification.officialOutputsWrittenByBuilder).toBe(false)
    expect(output.verification.historicalRowsMutatedByBuilder).toBe(false)
    if (process.env.REGISTRATION_V2_WORKER_OUTPUT) {
      writeFileSync(process.env.REGISTRATION_V2_WORKER_OUTPUT, JSON.stringify({input, output}) + '\n')
    }
  }, 60000)
})
