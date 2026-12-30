import test from 'node:test'
import assert from 'node:assert/strict'
import {createShortlistSnapshotStore} from '../../src/pages/dashboard/transfers/shortlistSnapshotStore.ts'
import {createCheckpointUploadPacer} from './edge/universal-race-stage-safe-resume/checkpoint-upload-pacing.mjs'
const tick=()=>new Promise(resolve=>setImmediate(resolve))
const snapshot=(id)=>({rider_ids:[id],is_premium:false,free_additions_per_day:2,premium_unlimited_additions:false,additions_used_today:0,free_additions_left_today:2,next_addition_coin_cost:0,coin_balance:5,active_shortlist_count:1,active_shortlist_limit:50})
test('1,000 rider buttons and 1,000 invalidations share two requests, stale response discarded',async()=>{
  let calls=0,resolve=[]
  const store=createShortlistSnapshotStore(()=>{calls++;return new Promise(r=>resolve.push(r))})
  const states=new Map()
  const unsubs=Array.from({length:1000},(_,i)=>store.subscribe('club-a',s=>states.set(i,s)))
  await tick();assert.equal(calls,1)
  for(let i=0;i<1000;i++)store.invalidateAll()
  resolve.shift()(snapshot('obsolete'));await tick()
  assert.equal(calls,2);assert.equal(states.get(0).data,null)
  resolve.shift()(snapshot('current'));await tick()
  assert.equal(states.size,1000);for(const s of states.values())assert.deepEqual(s.data.rider_ids,['current'])
  unsubs.forEach(u=>u())
})
test('distinct clubs isolated; failed snapshot leaves action disabled and later refresh recovers',async()=>{
  let failure=true
  let calls=[]
  let a,b
  const store=createShortlistSnapshotStore(async club=>{calls.push(club);if(club==='a'&&failure)throw Error('timeout');return snapshot(club)})
  const ua=store.subscribe('a',s=>a=s),ub=store.subscribe('b',s=>b=s)
  await tick()
  assert.equal(a.data,null);assert.equal(a.error,'timeout');assert.deepEqual(b.data.rider_ids,['b'])
  failure=false;store.invalidateAll();await tick()
  assert.deepEqual(a.data.rider_ids,['a']);assert.deepEqual(b.data.rider_ids,['b']);assert.equal(calls.length,4)
  ua();ub()
})
test('unmount before request and during in-flight does not publish to removed listeners',async()=>{
  let calls=0,resolve
  const store=createShortlistSnapshotStore(()=>{calls++;return new Promise(r=>resolve=r)})
  let u=store.subscribe('a',()=>{});u();await tick();assert.equal(calls,0)
  let seen=0;u=store.subscribe('a',()=>seen++);await tick();u();let before=seen
  resolve(snapshot('a'));await tick();assert.equal(seen,before)
})
test('pacing spans 200 chunks without changing ordering, bytes or adding delay to slow RPCs',async()=>{
  let time=0,waits=[],starts=[],output=[]
  const pace=createCheckpointUploadPacer(150,()=>time,async ms=>{waits.push(ms);time+=ms})
  const input=Array.from({length:200},(_,i)=>JSON.stringify({i,name:'rider🚴',value:i*10}))
  for(const piece of input){await pace();starts.push(time);output.push(piece);time+=50}
  assert.deepEqual(output,input);assert.equal(waits.length,199);assert.equal(starts.at(-1),199*150)
  assert.ok(starts.slice(1).every((t,i)=>t-starts[i]>=150))
  time+=1000;let previous=waits.length;await pace();assert.equal(waits.length,previous)
})
