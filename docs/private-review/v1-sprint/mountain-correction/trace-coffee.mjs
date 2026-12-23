import {readFileSync,writeFileSync,mkdtempSync} from 'node:fs'
import {dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
const [fixture,engine]=process.argv.slice(2)
const c=JSON.parse(readFileSync(fixture,'utf8')).find(c=>c.name==='Coffee Highlands Tour'&&c.stage_number===4)
if(!c)throw Error('Missing fixture')
const source=readFileSync(engine,'utf8')
const marker='  if (!replayPublicationPolicy.publishable) {'
if(source.split(marker).length!==2)throw Error('Unexpected engine source')
const instrumented=source.replace(marker,`  if (!replayPublicationPolicy.publishable) {
    const id='059d627c-c501-44e9-a874-1f0dcd6f2344';
    console.log(JSON.stringify({physical:roadRaceResolution?.phase4Finish?.profileClimbSelections?.map(s=>({start:s.kmStart,end:s.kmEnd,rider:s.riders.find(r=>r.riderId===id)})),final:roadRaceResolution?.phase4Finish?.riderStates?.find(r=>r.riderId===id)}));
    for(const cp of replayTimeline.checkpoints){
      console.log(JSON.stringify({checkpoint:cp.checkpointId,km:cp.raceProgress.kmFromStart,group:cp.groups.find(g=>g.riderIds.includes(id))?.displayCode,breakaway:cp.groups.filter(g=>g.displayCode.startsWith('B')).flatMap(g=>g.riderIds),events:cp.commentary.map(e=>({type:e.eventType,title:e.title,riders:e.riderIds}))}));
    }
`)
const temp=resolve(dirname(engine),'line.coffee-diagnostic.ts')
if(temp===resolve(engine))throw Error('Unsafe path')
writeFileSync(temp,instrumented,{flag:'wx'})
const core=await import(pathToFileURL(temp).href)
try{core.runRaceEngine(structuredClone(c.input))}catch(e){console.log(String(e));process.exitCode=1}
