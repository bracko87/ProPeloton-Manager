import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import {prepareVersionIMountainInput} from '../../supabase/functions/universal-race-stage-safe-resume/prepare-version-i-mountain.mjs'
const source=readFileSync(new URL('../../supabase/functions/universal-race-stage-safe-resume/index.ts',import.meta.url),'utf8')
const helpers=source.slice(source.indexOf('function finishLabelMismatch('),source.indexOf('async function executeStep('))
const handler=source.slice(source.lastIndexOf('Deno.serve('))
const build=new Function('Deno','EdgeRuntime','authorized','createClient','env','rpc','object','executeStep','jsonResponse','CONTRACT','fetch','console',stripTypeScriptTypes(helpers+handler)+';return finishLabelMismatch')
function simulate(allowed,status) {
 let run,task
 const sent=[]
 const mismatch=build({serve:f=>run=f},{waitUntil:f=>task=f},async()=>allowed,()=>({}),()=>'',async()=>({status:'claimed'}),v=>v,async()=>({status}),(_,code)=>code,'test',async(...args)=>sent.push(args),{log(){}})
 return {run,sent,mismatch,wait:()=>task}
}
test('chained step works after the response closes all incoming request properties',async()=>{
 for(const [allowed,status,count] of [[true,'step_completed',1],[false,'step_completed',0],[true,'completed',0]]){
  const sim=simulate(allowed,status)
  const {proxy,revoke}=Proxy.revocable({method:'POST',url:'https://example.invalid/safe',headers:new Headers({'x-universal-race-worker-secret':'fixture'})},{})
  assert.equal(await sim.run(proxy),allowed?202:403)
  revoke()
  await sim.wait()
  assert.equal(sim.sent.length,count)
  if(count){
   const [url,opt]=sim.sent[0]
   assert.equal(url,'https://example.invalid/safe')
   assert.equal(opt.headers['x-universal-race-worker-secret'],'fixture')
   assert.deepEqual(JSON.parse(opt.body),{action:'tick',chained:true})
  }
 }
})
test('finish label disagreement is observable without changing canonical points',()=>{
 const input={stage:{stageFormat:'road_race',terrainType:'mountain',distanceKm:20,profilePoints:[{km:0,elevationM:100},{km:20,elevationM:200}],elevationGainM:900,summitFinish:false,finishType:'flat_finish'},points:[{pointType:'FINISH',metadata:{finish_type:'flat_finish',is_summit_finish:false},pointsScheme:[15,12],timeBonusSeconds:[10,6]}]}
 const before=structuredClone(input)
 const out=prepareVersionIMountainInput(input,[{km:20,length_km:10,avg_gradient:6}]).input
 const {mismatch}=simulate(false,'')
 assert.equal(mismatch(input),false)
 assert.equal(out.stage.finishType,'summit_finish')
 assert.equal(mismatch(out),true)
 assert.deepEqual(out.points,before.points)
 assert.deepEqual(input,before)
 if(process.env.VERSION_I_SNAPSHOT){
  const {inputSnapshot}=JSON.parse(readFileSync(process.env.VERSION_I_SNAPSHOT,'utf8'))
  assert.equal(mismatch(inputSnapshot),true)
 }
})
