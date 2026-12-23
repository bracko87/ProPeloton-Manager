import {readFileSync,writeFileSync,unlinkSync} from 'node:fs'
import {dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileSummit} from './reconcile-summit.mjs'
import assert from 'node:assert/strict'
const [fixture,engine]=process.argv.slice(2)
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
const temp=resolve(dirname(engine),'line.combined-test.ts')
writeFileSync(temp,patched,{flag:'wx'})
const core=await import(pathToFileURL(temp).href)
const original=await import(pathToFileURL(resolve(engine)).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
for(const c of cases){
 try{
 const x=structuredClone(c.input)
 const eligible=x.stage.stageFormat==='road_race'&&x.stage.terrainType==='mountain'&&x.stage.summitFinish===true
 if(eligible){
 const climb=(c.climbs??[]).find(v=>Math.abs(Number(v.km)-x.stage.distanceKm)<=0.25&&Number(v.length_km)>=6&&Number(v.avg_gradient)>=5)
 if(climb){x.stage=reconcileSummit(x.stage,climb);x.stage.elevationGainM=c.input.stage.elevationGainM}
 x.stage.summitFinishSelectivityV1=true
 }
 const r=core.runRaceEngine(x)
 let classificationIdentical=null
 if(!eligible&&!(c.name==='Coffee Highlands Tour'&&c.stage_number===4)){
 const b=original.runRaceEngine(structuredClone(c.input))
 assert.deepEqual(r.finishResolution.classification,b.finishResolution.classification)
 classificationIdentical=true
 }
 assert.equal(r.validationPassed,true)
 assert.equal(r.replaySynchronization?.synchronized,true)
 const rows=r.finishResolution.classification.filter(v=>v.status==='finished')
 console.log(JSON.stringify({name:c.name,stage:c.stage_number,eligible,classificationIdentical,finishers:rows.length,sameTime:rows.filter(v=>v.gapSeconds===0).length,within40:rows.filter(v=>v.gapSeconds<=40).length,maxGap:Math.max(...rows.map(v=>v.gapSeconds)),validation:r.validationPassed,replay:r.replaySynchronization?.synchronized,issues:r.replaySynchronization?.issues}))
 }catch(e){console.log(JSON.stringify({name:c.name,stage:c.stage_number,error:String(e)}));process.exitCode=1}
}

unlinkSync(temp)
