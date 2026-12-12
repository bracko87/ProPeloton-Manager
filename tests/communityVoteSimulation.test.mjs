import test from 'node:test'
import assert from 'node:assert/strict'
import {initialSimulation,startSimulation,claimSimulation,PROVIDERS} from '../src/lib/communityVoteSimulation.mjs'
const t=Date.parse('2026-12-07T12:00:00Z')
test('waiting period, payment, duplicate and next day',()=>{let s=startSimulation(initialSimulation(),PROVIDERS[0],t);assert.equal(claimSimulation(s,PROVIDERS[0],t+29999),s);s=claimSimulation(s,PROVIDERS[0],t+30000);assert.equal(s.wallet,101);assert.equal(startSimulation(s,PROVIDERS[0],t+60000),s);s=startSimulation(s,PROVIDERS[0],t+86400000);s=claimSimulation(s,PROVIDERS[0],t+86430000);assert.equal(s.wallet,102)})
test('42 attempts across six available sites earn exactly 15 coins',()=>{let s=initialSimulation();for(let day=0;day<7;day++)for(const p of PROVIDERS){const now=t+day*86400000;s=claimSimulation(startSimulation(s,p,now),p,now+30000)}assert.equal(s.events.length,42);assert.equal(s.wallet,115);assert.equal(s.carry,0)})
test('expired attempt and unknown provider rejected',()=>{const s=startSimulation(initialSimulation(),PROVIDERS[0],t);assert.equal(claimSimulation(s,PROVIDERS[0],t+1800000),s);assert.equal(startSimulation(s,'Facebook',t),s);for(const p of ['Web Game Charts','SlowDen','OnlineSportManagers'])assert.equal(startSimulation(s,p,t),s)})
