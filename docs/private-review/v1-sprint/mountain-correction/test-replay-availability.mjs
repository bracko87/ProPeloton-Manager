import {readFileSync,writeFileSync} from 'node:fs'
import {dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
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
const temp=resolve(dirname(engine),'line.availability-test.ts')
writeFileSync(temp,patched,{flag:'wx'})
const core=await import(pathToFileURL(temp).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
for(const c of cases){
 try{
 const r=core.runRaceEngine(structuredClone(c.input))
 const rows=r.finishResolution.classification.filter(v=>v.status==='finished')
 console.log(JSON.stringify({name:c.name,stage:c.stage_number,finishers:rows.length,sameTime:rows.filter(v=>v.gapSeconds===0).length,within40:rows.filter(v=>v.gapSeconds<=40).length,maxGap:Math.max(...rows.map(v=>v.gapSeconds)),validation:r.validationPassed,replay:r.replaySynchronization?.synchronized,issues:r.replaySynchronization?.issues}))
 }catch(e){console.log(JSON.stringify({name:c.name,stage:c.stage_number,error:String(e)}));process.exitCode=1}
}
