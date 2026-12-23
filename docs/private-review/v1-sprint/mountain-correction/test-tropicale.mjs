import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileSummit} from './reconcile-summit.mjs'
const [fixture,engine]=process.argv.slice(2)
const raw=JSON.parse(readFileSync(fixture,'utf8'))
const input=Array.isArray(raw)?raw[0].input:raw.input??raw
assert.equal(input.stage.stageId,'dcdbf6b3-3648-44c3-ace9-a11d6120f32e')
assert.equal(input.riders.length,106)
const core=await import(pathToFileURL(resolve(engine)).href)
for(const corrected of [false,true]){
 const x=structuredClone(input)
 if(corrected)x.stage=reconcileSummit(x.stage,{km:138,length_km:11.8,avg_gradient:6.4})
 const result=core.runRaceEngine(x)
 const rows=result.finishResolution.classification.filter(r=>r.status==='finished')
 const gaps=rows.map(r=>r.gapSeconds)
 if(!corrected)assert.equal(rows.length,105)
 if(!corrected)assert.equal(gaps.filter(g=>g===0).length,65)
 console.log(JSON.stringify({corrected,elevationGainM:x.stage.elevationGainM,finishers:rows.length,sameTime:gaps.filter(g=>g===0).length,within40:gaps.filter(g=>g<=40).length,maxGap:Math.max(...gaps),nonFinishers:result.finishResolution.classification.filter(r=>r.status!=='finished'),incidents:result.phase10Incidents,replaySynchronization:result.replaySynchronization,top10:rows.slice(0,10).map(r=>({riderId:r.riderId,gap:r.gapSeconds}))}))
}
