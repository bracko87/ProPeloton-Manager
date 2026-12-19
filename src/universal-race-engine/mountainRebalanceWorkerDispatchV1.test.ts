import { describe,it,expect } from 'vitest';
import { resolveMountainWorkerCoreV1 } from './mountainRebalanceWorkerDispatchV1';
const stageId='stage-1', sha='a'.repeat(40);
const pin={lane:'mountain_rebalance_v1',stageId,sourceCommit:sha};
const original={lane:'existing_routing',stageId};
const args={stageId,decision:pin,resuming:false,existingCore:'original',candidateCores:{[sha]:'candidate'}};
describe('persisted worker dispatch',()=>{
 it('selects candidate',()=>expect(resolveMountainWorkerCoreV1(args)).toBe('candidate'));
 it('preserves original',()=>expect(resolveMountainWorkerCoreV1({...args,decision:original})).toBe('original'));
 it('resumes pinned candidate',()=>expect(resolveMountainWorkerCoreV1({...args,resuming:true,checkpointDecision:pin})).toBe('candidate'));
 it('rejects missing decision',()=>expect(()=>resolveMountainWorkerCoreV1({...args,decision:null})).toThrow());
 it('rejects missing checkpoint',()=>expect(()=>resolveMountainWorkerCoreV1({...args,resuming:true})).toThrow());
 it('rejects original checkpoint for candidate',()=>expect(()=>resolveMountainWorkerCoreV1({...args,resuming:true,checkpointDecision:original})).toThrow());
 it('rejects candidate checkpoint for original',()=>expect(()=>resolveMountainWorkerCoreV1({...args,decision:original,resuming:true,checkpointDecision:pin})).toThrow());
 it('rejects unavailable revision',()=>expect(()=>resolveMountainWorkerCoreV1({...args,candidateCores:{}})).toThrow());
 it('rejects wrong stage',()=>expect(()=>resolveMountainWorkerCoreV1({...args,stageId:'other'})).toThrow());
 it('rejects unknown lane',()=>expect(()=>resolveMountainWorkerCoreV1({...args,decision:{...pin,lane:'unknown'}})).toThrow());
});
