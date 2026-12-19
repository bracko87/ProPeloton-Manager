import { requireMountainRebalancePinV1, assertMountainRebalanceRecoveryV1 } from './mountainRebalancePinV1.ts';

/** Candidate dispatch must use the persisted stage decision, not a fresh rollout decision. */
export function resolveMountainWorkerCoreV1<T>(args: {
 stageId: string;
 decision: unknown;
 checkpointDecision?: unknown;
 resuming: boolean;
 existingCore: T;
 candidateCores: Readonly<Record<string, T>>;
}): T {
 const {stageId, decision, checkpointDecision, resuming, existingCore, candidateCores}=args;
 if (!decision || typeof decision !== 'object') throw new Error('Missing stage engine decision');
 const d=decision as {lane?:unknown;stageId?:unknown};
 if (!stageId || d.stageId!==stageId) throw new Error('Stage engine decision mismatch');
 if (d.lane==='existing_routing') {
   if (resuming && checkpointDecision !== undefined) {
     const c=checkpointDecision as {lane?:unknown;stageId?:unknown}|null;
     if (!c || c.lane!=='existing_routing' || c.stageId!==stageId) throw new Error('Existing engine checkpoint mismatch');
   }
   return existingCore;
 }
 const supported=Object.keys(candidateCores);
 const pin=resuming
   ? assertMountainRebalanceRecoveryV1(decision,checkpointDecision,stageId,supported)
   : requireMountainRebalancePinV1(decision,stageId,supported);
 if (!Object.prototype.hasOwnProperty.call(candidateCores,pin.sourceCommit)) throw new Error('Candidate core unavailable');
 const core=candidateCores[pin.sourceCommit];
 if (core==null) throw new Error('Candidate core unavailable');
 return core;
}
