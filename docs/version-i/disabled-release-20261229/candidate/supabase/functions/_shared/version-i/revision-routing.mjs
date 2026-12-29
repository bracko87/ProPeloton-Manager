// The stage reservation is authoritative, even after assignments are disabled.
import { correctedRevision } from './candidate-revision.mjs'
export const originalRevision = '3668d217266411773650bb36b0411d6e082e0520'
export const pilotLane = 'v1_terrain_i'

export function selectRevision(route, stage, run) {
  if (!stage || !run || route?.stage !== stage || route?.run !== run)
    throw Error('Pilot identity mismatch')
  const { lane, revision } = route
  if (lane === 'original' && revision === null) return { lane, revision, corrected: false }
  if (lane !== pilotLane || ![originalRevision, correctedRevision].includes(revision))
    throw Error('Pilot source mismatch')
  return { lane, revision, corrected: revision === correctedRevision }
}

export function verifyCheckpoint(route, step, run, cp) {
  if (!Number.isInteger(step) || step < 0 || step > 10 || !cp || typeof cp !== 'object' || Array.isArray(cp))
    throw Error('Invalid safe checkpoint')
  if (route.revision === null) {
    if (cp.selectedEngineLaneV1 === pilotLane || cp.terrainPilotRunId != null ||
        [originalRevision, correctedRevision].includes(cp.selectedEngineSourceCommit))
      throw Error('Unexpected pilot checkpoint')
    return
  }
  if (step === 0) {
    if (Object.keys(cp).length) throw Error('Invalid initial checkpoint')
    return
  }
  if (cp.selectedEngineLaneV1 !== pilotLane || cp.selectedEngineSourceCommit !== route.revision ||
      cp.terrainPilotRunId !== run || !cp.sourceInput || !cp.calculationInput || !cp.phase9Modifiers)
    throw Error('Invalid terrain checkpoint')
}

export function verifyInputIdentity(input, stage, race) {
  if (input?.stage?.stageId !== stage || !race || input.stage.raceId !== race ||
      input.race?.raceId !== race) throw Error('Version I input identity mismatch')
}
