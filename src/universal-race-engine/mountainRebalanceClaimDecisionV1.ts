import { shouldSelectMountainRebalanceV1, type MountainRebalanceRoutingInput } from './mountainRebalanceRoutingV1';
import { requireMountainRebalancePinV1, type MountainRebalancePinV1 } from './mountainRebalancePinV1';

export type MountainRebalanceClaimDecisionV1 =
  | Readonly<{ lane: 'existing_routing'; stageId: string }>
  | MountainRebalancePinV1;

/** Pure decision only. Persistence must occur atomically under the stage claim lock. */
export function decideMountainRebalanceClaimV1(
  stageId: string,
  routing: MountainRebalanceRoutingInput,
  persisted: unknown,
  candidateSourceCommit: string,
  supportedSourceCommits: readonly string[],
): MountainRebalanceClaimDecisionV1 {
  if (!stageId) throw new Error('Missing stage identity');
  if (persisted !== null && persisted !== undefined) {
    if (typeof persisted !== 'object') throw new Error('Invalid persisted stage decision');
    const decision = persisted as Partial<MountainRebalanceClaimDecisionV1>;
    if (decision.stageId !== stageId) throw new Error('Stage decision identity mismatch');
    if (decision.lane === 'existing_routing') return Object.freeze({ lane: 'existing_routing', stageId });
    return requireMountainRebalancePinV1(persisted, stageId, supportedSourceCommits);
  }
  if (!shouldSelectMountainRebalanceV1(routing)) return Object.freeze({ lane: 'existing_routing', stageId });
  return requireMountainRebalancePinV1(
    { lane: 'mountain_rebalance_v1', stageId, sourceCommit: candidateSourceCommit },
    stageId, supportedSourceCommits,
  );
}
