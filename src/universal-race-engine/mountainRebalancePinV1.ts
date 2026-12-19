// Private integration component. Does not activate or replace any worker.
export type MountainRebalancePinV1 = Readonly<{
  lane: 'mountain_rebalance_v1'
  stageId: string
  sourceCommit: string
}>

export function requireMountainRebalancePinV1(
  persisted: unknown,
  stageId: string,
  supportedSourceCommits: readonly string[],
): MountainRebalancePinV1 {
  if (!persisted || typeof persisted !== 'object') {
    throw new Error('Missing persisted mountain rebalance pin')
  }
  const pin = persisted as Partial<MountainRebalancePinV1>
  if (pin.lane !== 'mountain_rebalance_v1' ||
      !stageId || pin.stageId !== stageId ||
      typeof pin.sourceCommit !== 'string' ||
      !/^[0-9a-f]{40}$/.test(pin.sourceCommit) ||
      !supportedSourceCommits.includes(pin.sourceCommit)) {
    throw new Error('Invalid or unsupported mountain rebalance pin')
  }
  return Object.freeze({ lane: pin.lane, stageId, sourceCommit: pin.sourceCommit })
}

export function assertMountainRebalanceRecoveryV1(
  persisted: unknown,
  checkpoint: unknown,
  stageId: string,
  supportedSourceCommits: readonly string[],
): MountainRebalancePinV1 {
  const pin = requireMountainRebalancePinV1(persisted, stageId, supportedSourceCommits)
  const saved = requireMountainRebalancePinV1(checkpoint, stageId, supportedSourceCommits)
  if (pin.sourceCommit !== saved.sourceCommit) {
    throw new Error('Mountain rebalance checkpoint source mismatch')
  }
  return pin
}
