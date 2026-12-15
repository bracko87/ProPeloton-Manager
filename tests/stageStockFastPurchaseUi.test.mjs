// Exercise the real Stage stock UI and real StagePlansTab purchase handler
// with synthetic inventory. No network calls, actual clubs or finance writes.
import assert from 'node:assert/strict'
import {test} from 'node:test'
import fs from 'node:fs'
import {build} from 'esbuild'
import {createRequire} from 'node:module'
import {JSDOM} from 'jsdom'
const require=createRequire(import.meta.url)
const source=fs.readFileSync('src/pages/dashboard/RacePreparation.tsx','utf8')
function extract(start,end,from=0){
  const a=source.indexOf(start,from),b=source.indexOf(end,a)
  assert.ok(a>=0&&b>a,'Missing source anchor: '+start)
  return source.slice(a,b)
}
const handler=extract('  async function handleFastPurchaseStageStock(): Promise<void> {','\nuseEffect(() => {\n  void refreshStageSupplyAvailability();')
const inventoryLine=extract('function StageSupplyInventoryLine({','function StageRaceSuppliesCard({')
const getQuantity=extract('function getSupplyAvailableQuantity(','function getStageWeatherRisk(')
const stockCardStart=source.indexOf('function StageRaceSuppliesCard({')
const markup=extract('      <div className="mt-4 rounded-2xl border border-slate-200 bg-white p-4">','\n      <div className="mt-4 rounded-xl border border-blue-200',stockCardStart)
const fixture=`
import React,{useState,useRef} from 'react'
import {STAGE_STOCK_KEYS,getStageStockShortages,purchaseMissingStageSupplies} from './src/pages/dashboard/race-preparation/stageStockFastPurchase'
const translations=${JSON.stringify(JSON.parse(fs.readFileSync('src/i18n/locales/en/racePreparation.json','utf8')).screen)}
function racePrepText(key,options={}){return (translations[key.split('.')[1]]||key).replace(/\\{\\{(\\w+)\\}\\}/g,(_,name)=>String(options[name]??''))}
function formatMoney(value){return '$'+value}
const toArray=value=>Array.isArray(value)?value:[]
${inventoryLine}
${getQuantity}
export default function Harness({mock}){
 const {needs:fastPurchaseNeeds,stageId:selectedStageSupplyId,teamId:selectedStageSupplyTeamId,disabled:fastPurchaseDisabled}=mock
 const [stageSupplyOptions,setStock]=useState(mock.rows())
 const [fastPurchasing,setFastPurchasing]=useState(false)
 const [fastPurchaseMessage,setFastPurchaseMessage]=useState(null)
 const [fastPurchaseError,setFastPurchaseError]=useState(null)
 const fastPurchaseInFlightRef=useRef(false),fastPurchaseMountedRef=useRef(true)
 const fastPurchaseScope='current-stage'
 const fastPurchaseScopeRef=useRef(fastPurchaseScope)
 const stageSupplyRefreshing=false
 const latestStockRefreshRef=useRef(async()=>{mock.refreshes++;setStock(mock.rows())})
 const getRaceSupplies=async clubId=>({club_id:mock.owner,items:STAGE_STOCK_KEYS.map(key=>({supply_key:key,catalog_item_id:'catalog:'+key}))})
 const supabase={rpc:async(name,args)=>{assertRpc(name,args);return {data:mock.rows(),error:null}}}
 function assertRpc(name,args){
   if(name!=='get_race_stage_supply_availability_v1'||args.p_stage_id!==selectedStageSupplyId||args.p_team_id!==selectedStageSupplyTeamId)throw Error('Incorrect stock scope')
 }
 const purchaseRaceSupplies=mock.purchase
 const makeIdempotencyKey=()=> 'test-'+mock.calls.length
 ${handler}
 const displayNeeds=fastPurchaseNeeds
 const supplyOptions=stageSupplyOptions
 const jerseyAvailable=getSupplyAvailableQuantity(supplyOptions,'race_jersey_complete')
 const rainAvailable=getSupplyAvailableQuantity(supplyOptions,'rain_jackets')
 const totalStockMissing=Object.values(getStageStockShortages(displayNeeds,supplyOptions)).reduce((a,b)=>a+b,0)
 const suppliesDisabledForTT=mock.timeTrial,stockRefreshing=false,stockRefreshError=null
 const onRefreshStock=()=>void latestStockRefreshRef.current({showStatus:true})
 const onFastPurchase=()=>{mock.pending=handleFastPurchaseStageStock()}
 return (${markup})
}
`.replaceAll('\\${','${')
// The outer template is evaluated at authoring time only for the imports
// and actual extracted source pieces.
const resolved=fixture.replace('PLACEHOLDER_UNUSED','')
const outfile='node_modules/.stage-stock-ui-test.cjs'
await build({stdin:{contents:resolved,resolveDir:process.cwd(),loader:'tsx'},bundle:true,format:'cjs',platform:'node',jsx:'automatic',outfile,external:['react','react/*','react-dom','react-dom/*']})
const dom=new JSDOM('<div id="app"></div>',{url:'http://localhost:8000/#/dashboard/race-preparation',pretendToBeVisual:true})
for(const [key,value] of Object.entries({window:dom.window,document:dom.window.document,navigator:dom.window.navigator,HTMLElement:dom.window.HTMLElement,IS_REACT_ACT_ENVIRONMENT:true})){
 Object.defineProperty(globalThis,key,{value,configurable:true,writable:true})
}
const React=require('react'),{createRoot}=require('react-dom/client'),Harness=require('./../'+outfile).default
const keys=['bidons_water_bottles','energy_gels','nutrition_packs','race_jersey_complete','rain_jackets']
function makeMock({disabled=false,timeTrial=false,fail=false,full=false}={}){
 const needs=Object.freeze(Object.fromEntries(keys.map((k,i)=>[k,[48,24,12,6,0][i]])))
 const stock=Object.fromEntries(keys.map((k,i)=>[k,[full?48:12,78,94,30,30][i]]))
 const mock={needs,stageId:'stage',teamId:'development',owner:'main',disabled,timeTrial,refreshes:0,calls:[],rows:()=>keys.map(key=>({supply_key:key,quantity_available:stock[key]})),pending:null}
 mock.purchase=async order=>{
  mock.calls.push(order)
  if(fail)throw Error('Insufficient cash')
  const key=order.catalogItemId.slice(8)
  stock[key]+=order.quantity
  return {ok:true,club_id:mock.owner,supply_key:key,catalog_item_id:order.catalogItemId,quantity:order.quantity,total_cost_cash:order.quantity*2}
 }
 return mock
}
async function render(mock,fn){
 const root=createRoot(document.getElementById('app'))
 await React.act(async()=>root.render(React.createElement(Harness,{mock})))
 try{await fn(document.querySelector('[data-stage-stock-fast-purchase]'))}
 finally{await React.act(async()=>root.unmount())}
}
test('real button: buys 36 bidons, immediately refreshes and preserves the draft',async()=>{
 const mock=makeMock(),original=JSON.stringify(mock.needs)
 await render(mock,async button=>{
  assert.equal(button.textContent,'Fast Purchase (36)')
  assert.equal(button.disabled,false)
  await React.act(async()=>{button.click();button.click();await mock.pending})
  assert.equal(mock.calls.length,1)
  assert.equal(mock.calls[0].quantity,36)
  assert.equal(mock.calls[0].clubId,'development')
  assert.equal(mock.refreshes,1)
  assert.ok(document.body.textContent.includes('48 / 48'))
  assert.ok(document.body.textContent.includes('Purchased 36 units for $72'))
  assert.equal(button.disabled,true)
  assert.equal(JSON.stringify(mock.needs),original)
 })
})
test('fully stocked and locked plans do not allow purchase',async()=>{
 for(const mock of [makeMock({full:true}),makeMock({disabled:true})]){
  await render(mock,async button=>{assert.equal(button.disabled,true);button.click();assert.equal(mock.calls.length,0)})
 }
})
test('time trials hide Fast Purchase',async()=>{
 await render(makeMock({timeTrial:true}),async button=>assert.equal(button,null))
})
test('failed purchase refreshes stock, shows error and does not change plan',async()=>{
 const mock=makeMock({fail:true}),original=JSON.stringify(mock.needs)
 await render(mock,async button=>{
  await React.act(async()=>{button.click();await mock.pending})
  assert.equal(mock.calls.length,1);assert.equal(mock.refreshes,1)
  assert.ok(document.querySelector('[role=alert]').textContent.includes('Purchase stopped'))
  assert.ok(document.body.textContent.includes('48 / 12'))
  assert.equal(JSON.stringify(mock.needs),original)
 })
})
