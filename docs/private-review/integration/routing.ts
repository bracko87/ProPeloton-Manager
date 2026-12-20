import { resolveMountainWorkerCoreV1 } from '../../../src/universal-race-engine/mountainRebalanceWorkerDispatchV1.ts'

export const revision = '6a510b0bfbb842856f471624f157807f1d3aa731'
export const lane = 'mountain_rebalance_v1'
type RecordV1 = Record<string, unknown>

export function readRoute(value: unknown, stageId: string, runId: string) {
  const row = value as RecordV1
  if (!stageId || !runId || row?.runId !== runId || row?.stageId !== stageId ||
      (row.lane === 'existing_routing' && row.sourceCommit != null)) {
    throw Error('Run or routing identity mismatch')
  }
  return resolveMountainWorkerCoreV1<boolean>({
    stageId, decision: row, resuming: false,
    existingCore: false, candidateCores: { [revision]: true }
  })
}

export function requireEligible(stage: RecordV1, id: string, specialist: boolean) {
  if (specialist || stage?.stageId !== id || stage.stageFormat !== 'road_race' ||
      stage.terrainType !== 'mountain' || stage.finishType !== 'flat_finish' ||
      stage.summitFinish !== false) throw Error('Mountain candidate stage conflict')
}

export function checkResume(candidate: boolean, checkpoint: RecordV1, step: number,
                            stageId: string, runId: string) {
  const saved = checkpoint.mountainPin as RecordV1 | undefined
  if (!Number.isInteger(step) || step < 0 || step > 10) throw Error('Invalid step')
  if (!candidate || step === 0) {
    if (saved !== undefined || checkpoint.selectedEngineLaneV1 === lane ||
        checkpoint.selectedEngineSourceCommit === revision ||
        (candidate && Object.keys(checkpoint).length)) throw Error('Unexpected mountain checkpoint')
    return
  }
  if (!readRoute(saved, stageId, runId) || checkpoint.selectedEngineLaneV1 !== lane ||
      checkpoint.selectedEngineSourceCommit !== revision) throw Error('Mountain recovery mismatch')
}
