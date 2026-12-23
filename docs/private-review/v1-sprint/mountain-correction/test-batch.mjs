import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileSummit} from './reconcile-summit.mjs'
import assert from 'node:assert/strict'
const [fixture,candidate,legacy]=process.argv.slice(2)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
const load=p=>import(p.startsWith('https://')?p:pathToFileURL(resolve(p)).href)
const old=await load(legacy), next=await load(candidate)
for(const c of cases){
 const input=c.input
 let baseline
 for(const [label,core] of [['legacy',old],['original',next],['corrected',next]]){
  try {
  const x=structuredClone(input)
  const eligible=x.stage.stageFormat==='road_race'&&x.stage.terrainType==='mountain'&&x.stage.summitFinish===true
  if(label==='corrected'&&eligible){
   const climb=(c.climbs??[]).find(v=>Math.abs(Number(v.km)-x.stage.distanceKm)<=0.25&&Number(v.length_km)>=6&&Number(v.avg_gradient)>=5)
   if(climb){x.stage=reconcileSummit(x.stage,climb);x.stage.elevationGainM=input.stage.elevationGainM}
   x.stage.summitFinishSelectivityV1=true
  }
  const r=core.runRaceEngine(x)
  const all=r.finishResolution.classification
  const rows=all.filter(v=>v.status==='finished')
  const gaps=rows.map(v=>v.gapSeconds)
  const signature=JSON.stringify(all)
  if(label==='original')baseline=signature
  if(label==='corrected'&&!eligible&&baseline!==undefined)assert.equal(signature,baseline,'Non-summit control changed')
  console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,eligible,finishers:rows.length,sameTime:gaps.filter(v=>v===0).length,within40:gaps.filter(v=>v<=40).length,maxGap:Math.max(...gaps),validation:r.validationPassed,replay:r.replaySynchronization?.synchronized,issues:r.replaySynchronization?.issues,unchanged:label==='corrected'?signature===baseline:undefined}))
  } catch(e) { console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,error:String(e),validation:false})); process.exitCode=1 }
 }
}
