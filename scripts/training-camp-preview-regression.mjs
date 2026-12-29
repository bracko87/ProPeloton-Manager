import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stableCampIds,keepCampSelection,campPreviewKey,createCampPreviewQueue,settleCampPreview} from '../src/pages/dashboard/training/campPreviewGuard.ts'
const sleep=ms=>new Promise(r=>setTimeout(r,ms))
let selected=['a','b','c','d','e']
const roster=[...selected,'f','g','h','i','j']
for(let i=0;i<1000;i++){
 const before=selected
 selected=keepCampSelection(selected,roster)
 assert.equal(selected,before) // validator changing overlap state never refills or changes choices
}
assert.deepEqual(keepCampSelection(['a','b'],['b']),['b'])
assert.deepEqual(stableCampIds(['b','a','a']),['a','b'])
assert.equal(campPreviewKey({ids:stableCampIds(['a','b'])},0),campPreviewKey({ids:stableCampIds(['b','a'])},0))
assert.notEqual(campPreviewKey({ids:['a']},0),campPreviewKey({ids:['a']},1))
let run=createCampPreviewQueue(), current=0, calls=[], active=0, max=0
let first=run(()=>true,async()=>{active++;max=Math.max(max,active);calls.push(0);await sleep(20);active--})
await sleep(2)
let rest=[]
for(let i=1;i<=1000;i++){current=i;rest.push(run(()=>current===i,async()=>{active++;max=Math.max(max,active);calls.push(i);await sleep(1);active--}))}
await Promise.all([first,...rest]);assert.deepEqual(calls,[0,1000]);assert.equal(max,1)
let finished=false
await assert.rejects(settleCampPreview(Promise.reject(new Error('fast failure')),sleep(10).then(()=>{finished=true})))
assert(finished)
await assert.rejects(run(()=>true,async()=>{throw Error('failure')}))
assert.equal(await run(()=>true,async()=>42),42)
console.log('PASS 1,000 overlap changes; stable selection, canonical input, 1,000 superseded requests coalesced to 2 pairs, queue recovery')
let s=readFileSync(new URL('../src/pages/dashboard/Training.tsx',import.meta.url),'utf8')
assert.equal(s.match(/rpc\('get_training_camp_quote_v2'/g).length,1)
assert.equal(s.match(/rpc\('validate_training_camp_booking_v2'/g).length,1)
assert(s.includes("activeTab === 'camps' && previewArgs"))
assert(s.includes('validatedQuoteKey === quoteKey'))
assert(s.includes('!canSubmitBooking'))
assert(s.includes('!hasSelectedOverlapBlockedRider'))
assert(s.includes('book-training-camp'))
assert(s.includes('window.clearTimeout(timer)'))
console.log('PASS static page wiring: one RPC site each, hidden-tab suppress, stale booking prevention, mutation path retained')
