import test from 'node:test'
import assert from 'node:assert/strict'
import { rewardQuarters, calculateVoteReward, utcWeekStart } from '../src/lib/communityVoteRewards.mjs'
test('tier boundaries',()=>{ for(const [n,q] of [[1,4],[5,4],[6,2],[15,2],[16,1],[35,1],[36,0],[100,0]]) assert.equal(rewardQuarters(n),q) })
test('weekly cap and fractional payouts',()=>{let carry=0,coins=0,quarters=0;for(let i=0;i<100;i++){const r=calculateVoteReward(i,carry);carry=r.carryQuarters;coins+=r.coins;quarters+=r.quarters}assert.equal(coins,15);assert.equal(quarters,60);assert.equal(carry,0)})
test('carry across UTC weeks',()=>{assert.equal(calculateVoteReward(0,3).carryQuarters,3);assert.equal(utcWeekStart('2026-12-13T23:59:59Z'),'2026-12-07T00:00:00.000Z');assert.equal(utcWeekStart('2026-12-14T00:00:00Z'),'2026-12-14T00:00:00.000Z')})
test('invalid inputs',()=>{assert.throws(()=>calculateVoteReward(-1,0));assert.throws(()=>calculateVoteReward(0,4));assert.throws(()=>rewardQuarters(1.5))})
