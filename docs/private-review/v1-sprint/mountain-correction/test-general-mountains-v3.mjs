import {readFileSync,writeFileSync,unlinkSync} from 'node:fs'
import {dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileMountain} from './reconcile-mountain-v2.mjs'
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
const temp=resolve(dirname(engine),'line.general-mountain-test.ts')
writeFileSync(temp,patched,{flag:'wx'})
const core=await import(pathToFileURL(temp).href)
const original=await import(pathToFileURL(resolve(engine)).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))

try{
for(const c of cases){
 const stage=c.input.stage
 const eligible=stage.stageFormat==='road_race'&&stage.terrainType==='mountain'
 let baseline
 for(const [label,engineCore] of [['general',core]]){
 try{
 const x=structuredClone(c.input)
 const before=JSON.stringify(x.stage)
 const result=reconcileMountain(x.stage,c.climbs)
 x.stage=result.stage
 const reconciled=result.changes.length>0
 assert.equal(x.stage.distanceKm,stage.distanceKm)
 assert.equal(x.stage.elevationGainM,stage.elevationGainM)
 if(!eligible)assert.equal(JSON.stringify(x.stage),before)
 if(eligible){
 const p=x.stage.profilePoints
 assert.equal(p[0].km,0)
 assert.equal(p.at(-1).km,stage.distanceKm)
 assert.ok(p.every((v,i)=>Number.isFinite(v.elevationM)&&(!i||v.km>p[i-1].km)))
 for(const c of result.changes){
 const a=p.find(v=>v.km===c.start),b=p.find(v=>v.km===c.end)
 assert.ok(Math.abs(b.elevationM-a.elevationM-c.targetGain)<0.00001)
 }
 // Explicit private experiment: only enable summit selectivity for a registered finish climb.
 x.stage.summitFinish=result.summitCandidate
 x.stage.summitFinishSelectivityV1=result.summitCandidate
 if(stage.summitFinish&&!result.summitCandidate)x.stage.finishType=p.at(-1).elevationM<p.at(-2).elevationM?'flat_finish':'uphill_finish'
 }
 const r=engineCore.runRaceEngine(x)
 const classification=r.finishResolution.classification
 if(label==='original')baseline=classification
 if(label==='corrected'&&!eligible&&baseline)assert.deepEqual(classification,baseline)
 assert.equal(r.validationPassed,true)
 assert.equal(r.replaySynchronization?.synchronized,true)
 const rows=classification.filter(v=>v.status==='finished')
 console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,eligible,reconciled,profileAudit:{changes:result.changes,rejectedChanges:result.rejectedChanges,proposedGain:result.proposedGain,warnings:result.warnings,sampledGain:result.sampledGain,summitCandidate:result.summitCandidate},finishers:rows.length,sameTime:rows.filter(v=>v.gapSeconds===0).length,within40:rows.filter(v=>v.gapSeconds<=40).length,maxGap:Math.max(...rows.map(v=>v.gapSeconds)),classification,validation:r.validationPassed,replay:r.replaySynchronization?.synchronized,issues:r.replaySynchronization?.issues}))
 }catch(e){console.log(JSON.stringify({name:c.name,stage:c.stage_number,label,error:String(e),validationErrors:e.errors??null}));process.exitCode=1}
 }
}
}finally{unlinkSync(temp)}
