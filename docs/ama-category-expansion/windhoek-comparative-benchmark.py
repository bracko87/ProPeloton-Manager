from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'windhoek-large-field-local.ts').read_text(encoding='utf-8')
s=s[:s.index('for(const count of [60,120,180])')]
s+="""
import { runRaceEngine as original } from '../../src/universal-race-engine/runRaceEngine.ts'
for(const count of [60,120,180]){
 const base=createExpandedFieldInput(count)
 const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:100,elevationGainM:data.reference_ascent_m,terrainType:'hilly',profileType:null,terrainPercentages:{flat:71.5,hilly:28.3,mountain:0.2,cobbled:0},profilePoints:profile.profilePoints},points:base.points.filter(x=>x.pointType==='START'||x.pointType==='FINISH').map(x=>({...x,kmFromStart:x.pointType==='FINISH'?100:0}))}
 const times={original:[] as number[],candidate:[] as number[]}
 const hashes={original:'',candidate:''}
 for(let i=0;i<4;i++){
  const order=(i%2===0?[['original',original],['candidate',runRaceEngine]]:[['candidate',runRaceEngine],['original',original]]) as [keyof typeof times,typeof runRaceEngine][]
  for(const [name,fn] of order){
   const t=performance.now()
   const result=fn(input)
   const elapsed=performance.now()-t
   assert.equal(result.validationPassed,true)
   assert.equal(result.terrain.maximumImportantGradient,name==='original'?0:4.965)
   const hash=createHash('sha256').update(JSON.stringify(result)).digest('hex')
   if(i===0)hashes[name]=hash
   else {assert.equal(hash,hashes[name]);times[name].push(elapsed)}
  }
 }
 const median=(a:number[])=>[...a].sort((a,b)=>a-b)[1]
 const a=median(times.original),b=median(times.candidate)
 console.log(JSON.stringify({riders:count,teams:base.teams.length,validationPassed:true,deterministic:true,samplesMs:times,medianMs:{original:a,candidate:b},overheadMs:b-a,overheadPct:(b/a-1)*100,hashes,production_status:'NOT_APPROVED'}))
}
"""
(p/'windhoek-comparative-benchmark-local.ts').write_text(s,encoding='utf-8')
print('Comparative benchmark runner generated')
