from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'windhoek-engine-smoke.ts').read_text(encoding='utf-8')
s=s[:s.index('const path=process.argv[2]')]
s+="""import { runRaceEngine as candidate } from '../../src/universal-race-engine/runRaceEngine.gradient-candidate.ts'
import assert from 'node:assert/strict'
const base=createValidInput()
const cases=[
  ['flat','road_race',[10,20,10]],
  ['hilly','road_race',[10,300,20]],
  ['mountain','road_race',[10,1800,400]],
  ['cobbled','road_race',[10,30,10]],
  ['individual_time_trial','individual_time_trial',[10,20,10]],
] as const
for(const [terrainType,stageFormat,z] of cases){
  const input={...base,stage:{...base.stage,terrainType,stageFormat,profileType:null,profilePoints:z.map((elevationM,i)=>({km:i*60,elevationM}))}}
  const a=runRaceEngine(input), b=candidate(input)
  assert.deepEqual(b,a)
  console.log('PASS coarse '+terrainType+' '+stageFormat)
}
const data=JSON.parse(readFileSync(process.argv[2],'utf8'))
const p=data.results.find((x:any)=>x.spacing_m===100)
const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:100,elevationGainM:data.reference_ascent_m,terrainType:'hilly',profileType:null,terrainPercentages:{flat:71.5,hilly:28.3,mountain:0.2,cobbled:0},profilePoints:p.profilePoints},points:base.points.filter(x=>x.pointType==='START'||x.pointType==='FINISH').map(x=>({...x,kmFromStart:x.pointType==='FINISH'?100:0}))}
const a=runRaceEngine(input),b=candidate(input)
assert.equal(a.terrain.maximumImportantGradient,0)
assert.equal(b.terrain.maximumImportantGradient,4.965)
assert.deepEqual({...b.terrain,maximumImportantGradient:0},a.terrain)
assert.deepEqual(candidate(input),b)
const times={original:[] as number[],candidate:[] as number[]}
for(let i=0;i<12;i++){
  for(const [name,fn] of (i%2?[['candidate',candidate],['original',runRaceEngine]]:[['original',runRaceEngine],['candidate',candidate]]) as [keyof typeof times,typeof runRaceEngine][]){
    const t=performance.now();fn(input);if(i>=2)times[name].push(performance.now()-t)
  }
}
const median=(x:number[])=>{const s=[...x].sort((a,b)=>a-b);return (s[4]+s[5])/2}
console.log(JSON.stringify({originalDifficulty:a.difficulty,candidateDifficulty:b.difficulty,medianMs:{original:median(times.original),candidate:median(times.candidate)},samples:times,production_status:'NOT_APPROVED'},null,2))
"""
(p/'gradient-engine-regression-local.ts').write_text(s,encoding='utf-8')
print('Local regression runner generated')
