import assert from 'node:assert/strict'
import {test} from 'node:test'
import {build} from 'esbuild'
import {mkdtemp,rm} from 'node:fs/promises'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {pathToFileURL} from 'node:url'
const dir=await mkdtemp(join(tmpdir(),'stage-fast-purchase-'))
await build({entryPoints:['src/pages/dashboard/race-preparation/stageStockFastPurchase.ts'],outfile:join(dir,'logic.mjs'),bundle:true,format:'esm',platform:'node'})
const {STAGE_STOCK_KEYS:keys,getStageStockShortages,purchaseMissingStageSupplies:buy}=await import(pathToFileURL(join(dir,'logic.mjs')).href)
await rm(dir,{recursive:true,force:true})
const [bidons,gels,nutrition,jerseys,jackets]=keys
const needs={ [bidons]:48,[gels]:24,[nutrition]:12,[jerseys]:6,[jackets]:0 }
const stock={ [bidons]:12,[gels]:78,[nutrition]:94,[jerseys]:30,[jackets]:30 }
const rows=values=>keys.map(key=>({supply_key:key,quantity_available:values[key]}))
function fixture({plan=needs,shown=stock,live=shown,teamId='main-team',owner='main-team',catalogMissing=null,failAt=0,changeAt=0,receiptInvalid=false,stockInvalid=false,refreshAfter=null}={}){
 const calls=[],catalogCalls=[],availabilityCalls=[]
 const current={...live}
 let active=true
 const deps={teamId,needs:Object.freeze({...plan}),displayedStock:Object.freeze(rows(shown).map(Object.freeze)),
  loadCatalog:async()=>{catalogCalls.push(teamId);return {club_id:owner,items:keys.filter(key=>key!==catalogMissing).map(key=>({supply_key:key,catalog_item_id:'catalog:'+key}))}},
  loadAvailability:async()=>{availabilityCalls.push(teamId);if(stockInvalid)return rows(current).slice(0,4);return rows(current)},
  makeIdempotencyKey:()=> 'unique-'+(calls.length+1),
  isCurrent:()=>active,
  purchase:async order=>{
   calls.push(order)
   if(failAt===calls.length)throw Error('Insufficient club cash')
   const key=order.catalogItemId.slice(8)
   current[key]+=order.quantity
   if(changeAt===calls.length)active=false
   if(refreshAfter)refreshAfter(current,calls.length)
   return {ok:true,club_id:owner,catalog_item_id:order.catalogItemId,supply_key:key,quantity:receiptInvalid?999:order.quantity,total_cost_cash:order.quantity*2}
  }}
 return {deps,calls,current,catalogCalls,availabilityCalls}
}
test('screenshot example: buy exactly 36 bidons, no other stock or plan mutation',async()=>{
 const f=fixture(),before=JSON.stringify(f.deps.needs)
 assert.equal(getStageStockShortages(needs,rows(stock))[bidons],36)
 const result=await buy(f.deps)
 assert.deepEqual(result,{purchased:[{key:bidons,quantity:36,cost:72}],error:null})
 assert.equal(f.current[bidons],48)
 assert.equal(f.calls.length,1)
 assert.equal(JSON.stringify(f.deps.needs),before)
 for(const key of keys.filter(k=>k!==bidons))assert.equal(f.current[key],stock[key])
})
test('multiple missing consumables and usable durable units are bought exactly',async()=>{
 const f=fixture({plan:{...needs,[jackets]:6},shown:{[bidons]:12,[gels]:20,[nutrition]:10,[jerseys]:4,[jackets]:5}})
 const r=await buy(f.deps)
 assert.equal(r.error,null)
 assert.deepEqual(r.purchased.map(p=>[p.key,p.quantity]),[[bidons,36],[gels,4],[nutrition,2],[jerseys,2],[jackets,1]])
 assert.equal(new Set(f.calls.map(c=>c.idempotencyKey)).size,5)
})
test('no shortage means no catalog request and no purchase',async()=>{
 const f=fixture({shown:{...stock,[bidons]:48}})
 assert.deepEqual(await buy(f.deps),{purchased:[],error:null})
 assert.equal(f.calls.length,0);assert.equal(f.catalogCalls.length,0)
})
test('fresh reservation-aware stock reduces stale displayed shortage',async()=>{
 const f=fixture({live:{...stock,[bidons]:40}})
 assert.equal((await buy(f.deps)).purchased[0].quantity,8)
})
test('never exceeds the displayed shortage if stock decreases',async()=>{
 const f=fixture({live:{...stock,[bidons]:0}})
 assert.equal((await buy(f.deps)).purchased[0].quantity,36)
})
test('another purchase already filled the shortage: no duplicate buy',async()=>{
 const f=fixture({live:{...stock,[bidons]:48}})
 assert.deepEqual(await buy(f.deps),{purchased:[],error:null})
 assert.equal(f.calls.length,0)
})
test('rechecks remaining item stock after earlier orders',async()=>{
 const f=fixture({shown:{...stock,[gels]:20},refreshAfter:(s,n)=>{if(n===1)s[gels]=24}})
 const result=await buy(f.deps)
 assert.equal(result.error,null);assert.equal(f.calls.length,1)
})
test('development team uses participating team ID and validates parent-owned receipt',async()=>{
 const f=fixture({teamId:'development-team',owner:'main-team'})
 const result=await buy(f.deps)
 assert.equal(result.error,null);assert.equal(f.calls[0].clubId,'development-team')
})
test('cash failure stops batch, retains confirmed successful purchases',async()=>{
 const f=fixture({shown:{...stock,[gels]:20,[nutrition]:0},failAt:2})
 const r=await buy(f.deps)
 assert.equal(r.error,'failed');assert.equal(r.purchased.length,1);assert.equal(f.calls.length,2)
 assert.equal(f.current[bidons],48);assert.equal(f.current[gels],20)
})
test('missing catalog item fails before any purchases',async()=>{
 const f=fixture({shown:{...stock,[gels]:20},catalogMissing:gels})
 assert.equal((await buy(f.deps)).error,'failed');assert.equal(f.calls.length,0)
})
test('malformed availability fails closed',async()=>{
 const f=fixture({stockInvalid:true})
 assert.equal((await buy(f.deps)).error,'failed');assert.equal(f.calls.length,0)
})
test('malformed receipt is not reported as success or automatically retried',async()=>{
 const f=fixture({receiptInvalid:true})
 const r=await buy(f.deps)
 assert.equal(r.error,'failed');assert.equal(r.purchased.length,0);assert.equal(f.calls.length,1)
})
test('stage change stops further purchases',async()=>{
 const f=fixture({shown:{...stock,[gels]:20},changeAt:1})
 const r=await buy(f.deps)
 assert.equal(r.error,'changed');assert.equal(r.purchased.length,1);assert.equal(f.calls.length,1)
})
test('stage already changed: no purchase',async()=>{
 const f=fixture();f.deps.isCurrent=()=>false
 assert.equal((await buy(f.deps)).error,'changed');assert.equal(f.calls.length,0)
})
