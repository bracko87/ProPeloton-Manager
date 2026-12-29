from pathlib import Path
p=Path(__file__).resolve().parent
for name in ['africa-selectivity-local','africa-selectivity-controlled-bridge-fix-local']:
 s=(p/(name+'.ts')).read_text(encoding='utf-8')
 old='runRaceEngine.gradient-candidate.ts' if name=='africa-selectivity-local' else 'runRaceEngine.bridge-candidate.ts'
 assert old in s
 s=s.replace(old,'runRaceEngine.bridge-candidate.ts')
 s="import { runRaceEngine as runCatchEngine } from '../../src/universal-race-engine/runRaceEngine.catch-candidate.ts'\n"+s
 a='const result=runRaceEngine(input)'
 assert s.count(a)==1
 s=s.replace(a,'''const previous=runRaceEngine(input)
 const result=runCatchEngine(input)
 for(const field of ['finishResolution','roadRaceResolution','groupAndTimeResolution','intermediatePointBattles','intermediatePointFinalization','postStageUpdate','terrain','difficulty'] as const) assert.deepEqual(result[field],previous[field],field)
 const checkpoints=result.replayTimeline.checkpoints
 const catches=checkpoints.filter(cp=>cp.commentary.some(e=>e.eventType==='catch'))
 const merges=checkpoints.filter(cp=>cp.commentary.some(e=>e.eventType==='bridge_merge'||e.eventType==='group_merge'))
 const simultaneous=catches.filter(cp=>merges.some(m=>Math.abs(m.raceProgress.kmFromStart-cp.raceProgress.kmFromStart)<=0.000001)).length
 console.log(JSON.stringify({key,officialAndPhysicalResultsIdentical:true,catches:catches.length,merges:merges.length,simultaneousCatchMerge:simultaneous,fullOutputIdentical:JSON.stringify(previous)===JSON.stringify(result)}))''')
 s=s.replace('assert.deepEqual(runRaceEngine(input),result)','assert.deepEqual(runCatchEngine(input),result)')
 (p/(name+'-combined-local.ts')).write_text(s,encoding='utf-8')
print('Combined baseline and tactical regression runners generated')
