from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-mountain-specialist-local.ts').read_text(encoding='utf-8')
a='const result=runRaceEngine(input)'
assert s.count(a)==1
s=s.replace(a,'''const result=runRaceEngine(input)
 if(key==='NEW-035-S2:summit_probe'){
 const enabled=structuredClone(input)
 Object.assign(enabled.stage,{summitFinishSelectivityV1:true})
 const probe=runRaceEngine(enabled)
 assert.deepEqual(runRaceEngine(enabled),probe)
 const summarize=(r:any)=>({
 winnerGroup:r.finishResolution.classification.filter((x:any)=>x.status==='finished'&&x.gapSeconds===0).length,
 maxGap:Math.max(...r.finishResolution.classification.filter((x:any)=>x.status==='finished').map((x:any)=>x.gapSeconds)),
 finalGroups:r.replayTimeline.checkpoints.at(-1)?.groups,
 roadKeys:Object.keys(r.roadRaceResolution),
 groupingKeys:Object.keys(r.groupAndTimeResolution)
 })
 const pts=input.stage.profilePoints
 console.log(JSON.stringify({summitFlagProbe:true,stage:input.stage.distanceKm,profileTail:pts.filter((x:any)=>x.km>=input.stage.distanceKm-25),disabled:summarize(result),enabled:summarize(probe)}))
 }
''')
(p/'africa-summit-flag-local.ts').write_text(s,encoding='utf-8')
print('Summit flag diagnostic generated')
