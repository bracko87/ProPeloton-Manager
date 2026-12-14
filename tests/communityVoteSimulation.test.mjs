import test from 'node:test'
import assert from 'node:assert/strict'
import {initialSimulation,startSimulation,claimSimulation,reconcileSimulation,PROVIDERS} from '../src/lib/communityVoteSimulation.mjs'
const t=Date.parse('2026-12-01T12:00:00Z'), DAY=86400000
const active=()=>({...initialSimulation(),accepted:true})
function complete(s,d){const now=t+d*DAY;for(const p of PROVIDERS)s=claimSimulation(startSimulation(s,p,now),p,now+30000);return s}
test('consent, delay, duplicate and unavailable',()=>{assert.equal(startSimulation(initialSimulation(),PROVIDERS[0],t).pending[PROVIDERS[0]],undefined);let s=startSimulation(active(),PROVIDERS[0],t);assert.equal(claimSimulation(s,PROVIDERS[0],t+29999),s);s=claimSimulation(s,PROVIDERS[0],t+30000);assert.equal(s.events.length,1);assert.equal(startSimulation(s,PROVIDERS[0],t+60000),s);for(const p of ['Web Game Charts','SlowDen','Facebook','OnlineSportManagers'])assert.equal(startSimulation(s,p,t),s)})
test('milestones are immediately credited',()=>{let s=active();for(let d=0;d<7;d++){s=complete(s,d);assert.equal(s.pendingCoins,0);assert.equal(s.wallet,[100,103,103,106,106,106,110][d])}assert.equal(s.cycle,0);assert.equal(s.streak,7)})
test('missed day resets progress, retains received rewards',()=>{let s=active();for(let d=0;d<9;d++)s=complete(s,d);assert.equal(s.wallet,113);assert.equal(s.pendingCoins,0);s=reconcileSimulation(s,t+10*DAY);assert.equal(s.pendingCoins,0);assert.equal(s.wallet,113);assert.equal(s.streak,0);assert.equal(s.cycle,0)})
test('30 days settles exactly 45 coins and ten limited Premium days, then restarts',()=>{let s=active();for(let d=0;d<30;d++)s=complete(s,d);assert.equal(s.wallet,145);assert.equal(s.limitedPremiumDays,10);assert.equal(s.pendingCoins,0);assert.equal(s.streak,0);assert.equal(s.cycle,0);for(let d=30;d<60;d++)s=complete(s,d);assert.equal(s.wallet,190);assert.equal(s.limitedPremiumDays,20)})
test('partial day and expired attempts do not advance',()=>{let s=startSimulation(active(),PROVIDERS[0],t);assert.equal(claimSimulation(s,PROVIDERS[0],t+1800000),s);s=claimSimulation(s,PROVIDERS[0],t+30000);assert.equal(s.streak,0);s=complete(s,1);assert.equal(s.streak,1)})

test('duplicate final confirmation cannot pay twice',()=>{let s=active();s=complete(s,0);s=complete(s,1);const now=t+DAY+30000;const next=claimSimulation(s,PROVIDERS.at(-1),now);assert.equal(next,s);assert.equal(next.wallet,103)})
