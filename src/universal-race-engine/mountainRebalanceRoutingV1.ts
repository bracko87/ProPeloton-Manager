// Private release candidate. Not wired to production workers.
export type MountainRebalanceRoutingInput = {
  enabled: boolean
  activationEpochMs: number
  scheduledEpochMs: number
  stageFormat: string
  terrainType: string
  finishType: string
  summitFinish: boolean
  // Must be established from authoritative run/checkpoint records, not inferred.
  history: 'verified_new' | 'existing' | 'unknown'
}
export function shouldSelectMountainRebalanceV1(input: MountainRebalanceRoutingInput): boolean {
  return input.enabled === true &&
    input.history === 'verified_new' &&
    Number.isFinite(input.activationEpochMs) &&
    input.activationEpochMs > 0 &&
    Number.isFinite(input.scheduledEpochMs) &&
    input.scheduledEpochMs >= input.activationEpochMs &&
    input.stageFormat === 'road_race' &&
    input.terrainType === 'mountain' &&
    input.finishType === 'flat_finish' &&
    input.summitFinish === false
}
