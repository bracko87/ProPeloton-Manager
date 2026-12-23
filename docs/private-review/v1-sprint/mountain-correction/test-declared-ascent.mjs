import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {reconcileSummit} from './reconcile-summit.mjs'
const [fixture,engine]=process.argv.slice(2)
const raw=JSON.parse(readFileSync(fixture,'utf8'))
const input=Array.isArray(raw)?raw[0].input:raw.input??raw
if(input.stage.stageId!=='dcdbf6b3-3648-44c3-ace9-a11d6120f32e')throw Error('Wrong fixture')
const core=await import(pathToFileURL(resolve(engine)).href)
for(const preserve of [false,true]){
 const x=structuredClone(input)
 x.stage=reconcileSummit(x.stage,{km:138,length_km:11.8,avg_gradient:6.4})
 if(preserve)x.stage.elevationGainM=input.stage.elevationGainM
 const r=core.runRaceEngine(x)
 const rows=r.finishResolution.classification.filter(v=>v.status==='finished')
 console.log(JSON.stringify({preserveDeclaredAscent:preserve,elevationGainM:x.stage.elevationGainM,finishers:rows.length,sameTime:rows.filter(v=>v.gapSeconds===0).length,within40:rows.filter(v=>v.gapSeconds<=40).length,maxGap:Math.max(...rows.map(v=>v.gapSeconds)),nonFinishers:r.finishResolution.classification.filter(v=>v.status!=='finished').map(v=>({riderId:v.riderId,status:v.status})),replaySynchronization:r.replaySynchronization,validationPassed:r.validationPassed}))
}
