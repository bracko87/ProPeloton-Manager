from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'windhoek-engine-smoke.ts').read_text(encoding='utf-8')
s=s[:s.index('const path=process.argv[2]')]
s+="""
import { runRaceEngine as candidate } from '../../src/universal-race-engine/runRaceEngine.gradient-candidate.ts'
import assert from 'node:assert/strict'
const stages=JSON.parse(readFileSync(process.argv[2],'utf8'))
assert.equal(stages.length,32)
const base=createValidInput()
let valid=0,changed=0,failed=0
for(const st of stages){
 try {
 const distance=Number(st.distance_km)
 const profilePoints=[...new Map<number,{km:number,elevationM:number}>(st.profile_points.map((p:any)=>[Math.max(0,Math.min(distance,p.km)),{km:Math.max(0,Math.min(distance,p.km)),elevationM:p.elevation_m}])).values()].sort((a,b)=>a.km-b.km)
 assert.equal(profilePoints[0].km,0)
 assert.equal(profilePoints.at(-1)?.km,distance)
 const raw=st.terrain_split
 const total=raw.flat+raw.hilly+raw.mountain+raw.cobbled
 const pct=(v:number)=>Number((100*v/total).toFixed(6))
 const terrainPercentages={flat:pct(raw.flat),hilly:pct(raw.hilly),mountain:pct(raw.mountain),cobbled:pct(raw.cobbled)}
 terrainPercentages.flat=Number((100-terrainPercentages.hilly-terrainPercentages.mountain-terrainPercentages.cobbled).toFixed(6))
 const itt=st.profile_type==='time_trial'
 const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:distance,elevationGainM:st.elevation_gain_m,terrainType:itt?'individual_time_trial':st.terrain_type,stageFormat:itt?'individual_time_trial':base.stage.stageFormat,profileType:null,terrainPercentages,profilePoints},points:base.points.filter(x=>x.pointType==='START'||x.pointType==='FINISH').map(x=>({...x,kmFromStart:x.pointType==='FINISH'?distance:0}))}
 const a=runRaceEngine(input),b=candidate(input)
 assert.equal(a.validationPassed,true,'original validation')
 assert.equal(b.validationPassed,true,'candidate validation')
 assert.deepEqual(candidate(input),b,'candidate determinism')
 const identical=JSON.stringify(a)===JSON.stringify(b)
 valid++;if(!identical)changed++
 console.log(JSON.stringify({stage:st.stage_title,identical,originalTerrain:a.terrain,candidateTerrain:b.terrain,originalDifficulty:a.difficulty,candidateDifficulty:b.difficulty}))
 } catch(e){failed++;console.log(JSON.stringify({stage:st.stage_title,error:String(e)}))}
}
console.log(JSON.stringify({valid,changed,failed,scope:'controlled riders; mirrored normalization; not historical replay'}))
assert.equal(failed,0)
"""
(p/'live-profile-regression-local.ts').write_text(s,encoding='utf-8')
print('Private comparative runner generated')
