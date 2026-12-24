import { describe, expect, it } from 'vitest';
import { decideMountainRebalanceClaimV1 as decide } from './mountainRebalanceClaimDecisionV1';
import type { MountainRebalanceRoutingInput } from './mountainRebalanceRoutingV1';
const sha = 'a'.repeat(40);
const stage = 'stage-1';
const eligible: MountainRebalanceRoutingInput = {
 enabled: true, activationEpochMs: 100, scheduledEpochMs: 200,
 stageFormat: 'road_race', terrainType: 'mountain', finishType: 'flat_finish',
 summitFinish: false, history: 'verified_new',
};
const choose = (routing: MountainRebalanceRoutingInput, persisted: unknown = null) =>
 decide(stage, routing, persisted, sha, [sha]);
describe('stage-level mountain claim decision', () => {
 it('pins eligible new stage', () => {
  expect(choose(eligible)).toEqual({lane:'mountain_rebalance_v1',stageId:stage,sourceCommit:sha});
 });
 it('keeps candidate on retry even after disabling rollout', () => {
  const pin = choose(eligible);
  expect(choose({...eligible,enabled:false,history:'existing'},pin)).toEqual(pin);
 });
 it('keeps original routing on retry after enabling rollout', () => {
  const pin = choose({...eligible,enabled:false});
  expect(choose(eligible,pin)).toEqual({lane:'existing_routing',stageId:stage});
 });
 it.each(['existing','unknown'] as const)('protects %s history', history => {
  expect(choose({...eligible,history}).lane).toBe('existing_routing');
 });
 it('rejects mismatched stage identity', () => {
  expect(()=>choose(eligible,{...choose(eligible),stageId:'other'})).toThrow();
 });
 it('rejects unsupported candidate revision', () => {
  expect(()=>choose(eligible,{...choose(eligible),sourceCommit:'b'.repeat(40)})).toThrow();
 });
 it('rejects malformed persisted decision', () => {
  expect(()=>choose(eligible,{})).toThrow();
 });
 it('rejects unknown lane', () => {
  expect(()=>choose(eligible,{stageId:stage,lane:'unknown'})).toThrow();
 });
 it('freezes decisions', () => {
  expect(Object.isFrozen(choose(eligible))).toBe(true);
  expect(Object.isFrozen(choose({...eligible,enabled:false}))).toBe(true);
 });
});
