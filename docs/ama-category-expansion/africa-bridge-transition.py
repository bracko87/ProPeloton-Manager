from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-bridge-candidate-bridge-fix-local.ts').read_text(encoding='utf-8')
anchor=' const result=runRaceEngine(input)'
assert s.count(anchor)==1
s=s.replace(anchor,anchor+'''
 const trace=result.replayTimeline.checkpoints.map((cp:any)=>({
  id:cp.checkpointId,phase:cp.phase,km:cp.raceProgress.kmFromStart,
  groups:cp.groups.map((g:any)=>({code:g.displayCode,lineage:g.physicalLineageId,rider33:g.riderIds.includes('expanded-rider-33')})),
  rider:cp.riderStates.find((r:any)=>r.riderId==='expanded-rider-33'),
  events:cp.commentary.filter((e:any)=>e.riderIds.includes('expanded-rider-33')).map((e:any)=>({type:e.eventType,lineage:e.physicalLineageId}))
 }))
 const changes=trace.filter((cp:any,i:number)=>i===0||cp.rider?.displayCode!==trace[i-1].rider?.displayCode||cp.events.length>0)
 console.log(JSON.stringify({key,transitionTrace:changes.map((cp:any)=>({id:cp.id,phase:cp.phase,km:cp.km,code:cp.rider?.displayCode,energy:cp.rider?.liveEnergyPercent,events:cp.events})),synchronization:result.replaySynchronization}))
 writeFileSync(process.argv[3]+'.'+key.replace(/[^a-zA-Z0-9-]/g,'_')+'.trace.json',JSON.stringify(trace,null,2))
''')
(p/'africa-bridge-transition-local.ts').write_text(s,encoding='utf-8')
print('Targeted rider transition trace runner generated')
