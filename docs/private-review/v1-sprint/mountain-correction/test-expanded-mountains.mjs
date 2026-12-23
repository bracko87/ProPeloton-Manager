import {readFileSync,writeFileSync,unlinkSync} from 'node:fs'
import {dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileSummit} from './reconcile-summit.mjs'
import assert from 'node:assert/strict'
const [fixture,engine,legacyUrl]=process.argv.slice(2)
const source=readFileSync(engine,'utf8')
const marker='    return [...riderIds].sort()\n  }\n\n  const mergeFrontGroupsIntoPeloton'
if(source.split(marker).length!==2)throw Error('Unexpected lineage source')
const patched=source.replace(marker,`    return [...riderIds].filter(id => !phase4.riderStates.some(row =>
      row.riderId === id && row.contactLossKm !== null &&
      row.contactLossGapPenaltySeconds > 0 &&
      row.contactLossKm <= kmFromStart + 0.000001 &&
      (row.contactLossRejoinKm == null || row.contactLossRejoinKm > kmFromStart + 0.000001)
    )).sort()
  }

  const mergeFrontGroupsIntoPeloton`)
const temp=resolve(dirname(engine),'line.expanded-test.ts')
writeFileSync(temp,patched,{flag:'wx'})
const core=await import(pathToFileURL(temp).href)
const original=await import(pathToFileURL(resolve(engine)).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
const legacy=await import(legacyUrl)
try{
for(const c of cases){
 const stage=c.input.stage
 const eligible=stage.stageFormat==='road_race'&&stage.terrainType==='mountain'&&stage.summitFinish===true
 let baseline
 for(const [label,engineCore] of [['legacy',legacy],['original',original],['corrected',core]]){
 try{
 const x=structuredClone(c.input)
 let reconciled=false
 if(label==='corrected'&&eligible){
 const climb=(c.climbs??[]).find(v=>Math.abs(Number(v.km)-stage.distanceKm)<=0.25&&Number(v.length_km)>=6&&Number(v.avg_gradient)>=5)
 if(climb){x.stage=reconcileSummit(x.stage,climb);x.stage.elevationGainM=stage.elevationGainM;reconciled=true}
 x.stage.summitFinishSelectivityV1=true
 }
 const r=engineCore.runRaceEngine(x)
 const classification=r.finishResolution.classification
 if(label==='original')baseline=classification
 if(label==='corrected'&&!eligible&&baseline)assert.deepEqual(classification,baseline)
 assert.equal(r.validationPassed,true)
 assert.equal(r.replaySynchronization?.synchronized,true)
 const rows=classification.filter(v=>v.status==='finished')
 console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,eligible,reconciled,finishers:rows.length,sameTime:rows.filter(v=>v.gapSeconds===0).length,within40:rows.filter(v=>v.gapSeconds<=40).length,maxGap:Math.max(...rows.map(v=>v.gapSeconds)),classification,validation:r.validationPassed,replay:r.replaySynchronization?.synchronized,issues:r.replaySynchronization?.issues}))
 }catch(e){console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,error:String(e)}));process.exitCode=1}
 }
}
}finally{unlinkSync(temp)}
