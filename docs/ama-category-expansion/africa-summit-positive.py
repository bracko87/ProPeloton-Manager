from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-mountain-specialist-local.ts').read_text(encoding='utf-8')
a='const result=runRaceEngine(input)'
assert s.count(a)==1
s=s.replace(a,'''const result=runRaceEngine(input)
 if(key==='NEW-035-S2:summit_probe'){
 const base=structuredClone(input)
 const end=base.stage.distanceKm, start=end-10
 const pts=base.stage.profilePoints
 const left=pts.filter((x:any)=>x.km<=start).at(-1)!
 const right=pts.find((x:any)=>x.km>=start)!
 const elevation=left.km===right.km?left.elevationM:left.elevationM+(right.elevationM-left.elevationM)*(start-left.km)/(right.km-left.km)
 base.stage.profilePoints=[...pts.filter((x:any)=>x.km<start),...Array.from({length:101},(_,i)=>({km:i===100?end:start+i/10,elevationM:elevation+i*7}))]
 base.stage.elevationGainM=base.stage.profilePoints.reduce((sum:number,x:any,i:number,arr:any[])=>sum+(i?Math.max(0,x.elevationM-arr[i-1].elevationM):0),0)
 const summarize=(r:any)=>({
 winnerGroup:r.finishResolution.classification.filter((x:any)=>x.status==='finished'&&x.gapSeconds===0).length,
 maxGap:Math.max(...r.finishResolution.classification.filter((x:any)=>x.status==='finished').map((x:any)=>x.gapSeconds)),
 groups:r.replayTimeline.checkpoints.at(-1)?.groups.map((g:any)=>({code:g.displayCode,count:g.riderIds.length})),
 roles:[2,3].map(n=>({role:n===2?'Sprinter':'Climber',gaps:r.finishResolution.classification.filter((x:any)=>x.status==='finished'&&(Number(x.riderId.split('-').at(-1))-n)%6===0).map((x:any)=>x.gapSeconds)}))
 })
 const results=[]
 for(const flag of [false,true]){
 const probe=structuredClone(base)
 Object.assign(probe.stage,{summitFinishSelectivityV1:flag})
 const out=runRaceEngine(probe)
 assert.deepEqual(runRaceEngine(probe),out)
 results.push({flag,...summarize(out)})
 }
 console.log(JSON.stringify({positiveControl:true,start,end,gradient:7,gain:700,totalAscent:base.stage.elevationGainM,results}))
 }
''')
(p/'africa-summit-positive-local.ts').write_text(s,encoding='utf-8')
print('Summit positive control generated')
