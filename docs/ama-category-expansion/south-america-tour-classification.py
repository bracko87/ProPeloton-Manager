from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'south-america-tour-fatigue-local.ts').read_text(encoding='utf-8')
a=' const result=runRaceEngine(input)'
assert s.count(a)==1
s=s.replace(' const base=createExpandedFieldInput(60)',' const base=createExpandedFieldInput(60)\n const totals=new Map<string,{time:number,points:number,kom:number,bonus:number,stages:number,rankSum:number}>()')
s=s.replace(a,''' const kom=base.points.find(x=>x.pointType==='KOM')!
 const schemes:Record<string,number[]>={'4':[5,3,2,1],'3':[10,6,4,2,1],'2':[15,10,6,4,2,1],'1':[20,15,10,6,4,2,1],HC:[25,20,15,10,6,4,2,1]}
 input.points=[...input.points,...s.kom_candidates.map((c:any,i:number)=>({...kom,stageId,pointId:stageId+'-kom-'+i,kmFromStart:c.km,komCategory:c.category,pointsScheme:schemes[c.category],timeBonusSeconds:[]}))].sort((a,b)=>a.kmFromStart-b.kmFromStart).map((x,i)=>({...x,sortOrder:i}))
 const result=runRaceEngine(input)
 const pub=buildProductionUniversalRaceOutput(input,result).publication
 const seen=new Set<string>()
 for(const x of pub.pointResults){
 const k=x.pointId+':'+x.riderId
 assert.ok(!seen.has(k));seen.add(k)
 const point=input.points.find(p=>p.pointId===x.pointId)!
 assert.ok(point)
 assert.equal(x.pointsAwarded,point.pointsScheme[x.rank-1]??0)
 assert.equal(x.bonusSecondsAwarded,point.timeBonusSeconds[x.rank-1]??0)
 }
 for(const r of pub.stageResults){
 if(r.status!=='finished'){totals.delete(r.riderId);continue}
 assert.ok(r.elapsedSeconds!==null&&Number.isFinite(r.elapsedSeconds))
 const awards=pub.pointResults.filter(x=>x.riderId===r.riderId)
 const sum=(type:string)=>awards.filter(x=>input.points.find(p=>p.pointId===x.pointId)?.pointType===type).reduce((a,b)=>a+b.pointsAwarded,0)
 assert.equal(r.finishPoints,sum('FINISH'))
 assert.equal(r.sprintPoints,sum('INTERMEDIATE_SPRINT'))
 assert.equal(r.mountainPoints,sum('KOM'))
 assert.equal(r.bonusSeconds,awards.reduce((a,b)=>a+b.bonusSecondsAwarded,0))
 const t=totals.get(r.riderId)??{time:0,points:0,kom:0,bonus:0,stages:0,rankSum:0}
 t.time+=r.elapsedSeconds!-r.bonusSeconds+r.penaltySeconds
 t.points+=r.finishPoints+r.sprintPoints
 t.kom+=r.mountainPoints;t.bonus+=r.bonusSeconds;t.stages++;t.rankSum+=r.rank??9999
 assert.equal(t.stages,s.stage)
 totals.set(r.riderId,t)
 }
 const standings=[...totals].map(([riderId,t])=>({riderId,...t}))
 const gc=standings.slice().sort((a,b)=>a.time-b.time||a.rankSum-b.rankSum||a.riderId.localeCompare(b.riderId))
 const sprint=standings.filter(x=>x.points>0).sort((a,b)=>b.points-a.points||a.riderId.localeCompare(b.riderId))
 const mountain=standings.filter(x=>x.kom>0).sort((a,b)=>b.kom-a.kom||a.riderId.localeCompare(b.riderId))
 console.log(JSON.stringify({classificationAudit:stageId,eligible:standings.length,gc:gc[0],sprint:sprint[0],mountain:mountain[0],gcTies:gc.filter(x=>x.time===gc[0]?.time).length,sprintTies:sprint.filter(x=>x.points===sprint[0]?.points).length,mountainTies:mountain.filter(x=>x.kom===mountain[0]?.kom).length}))
''')
(p/'south-america-tour-classification-local.ts').write_text(s,encoding='utf-8')
print('South American tour classification audit generated')
