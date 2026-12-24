import { describe, expect, it } from 'vitest'
import { shouldSelectMountainRebalanceV1, type MountainRebalanceRoutingInput } from './mountainRebalanceRoutingV1'
const eligible: MountainRebalanceRoutingInput = {enabled:true, activationEpochMs:1000, scheduledEpochMs:2000, stageFormat:'road_race', terrainType:'mountain', finishType:'flat_finish', summitFinish:false, history:'verified_new'}
describe('future-only mountain rebalance routing',()=>{
  it('selects an eligible new stage',()=>expect(shouldSelectMountainRebalanceV1(eligible)).toBe(true))
  const excluded: Partial<MountainRebalanceRoutingInput>[] = [
    {enabled:false},{history:'existing'},{history:'unknown'},{scheduledEpochMs:999},
    {activationEpochMs:0},{activationEpochMs:NaN},{scheduledEpochMs:Infinity},
    {terrainType:'flat'},{terrainType:'hilly'},{terrainType:'cobbled'},
    {finishType:'summit_finish'},{summitFinish:true},{stageFormat:'itt'},{stageFormat:'ttt'}
  ]
  it.each(excluded)('rejects %j', override=>expect(shouldSelectMountainRebalanceV1({...eligible,...override})).toBe(false))
})
