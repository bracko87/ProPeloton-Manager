from pathlib import Path
import json
p=Path(__file__).resolve().parent
root=p.parent.parent
source=root/'supabase/migrations/20261007164500_botswana_cuba_hidden_tours_v1.sql'
raw=source.read_text(encoding='utf-8')
races=json.loads(raw.split("all_data jsonb := '",1)[1].split("'::jsonb",1)[0])
stages=[dict(s,race_name=r['race']['name']) for r in races for s in r['stages']]
assert len(stages)==8
for s in stages:
    pts=s['profile_points']
    assert pts[0]['km']==0 and pts[-1]['km']==s['distance']
    assert all(b['km']-a['km']>=0.5 for a,b in zip(pts,pts[1:]))
(p/'existing-profile-fixtures-local.json').write_text(json.dumps(stages,ensure_ascii=False),encoding='utf-8')
s=(p/'windhoek-engine-smoke.ts').read_text(encoding='utf-8')
s=s[:s.index('const path=process.argv[2]')]
s+="""
import { runRaceEngine as candidate } from '../../src/universal-race-engine/runRaceEngine.gradient-candidate.ts'
import assert from 'node:assert/strict'
const stages=JSON.parse(readFileSync(process.argv[2],'utf8'))
const base=createValidInput()
for(const st of stages){
 const profilePoints=st.profile_points.map((p:any)=>({km:p.km,elevationM:p.elevation_m}))
 const terrainType=st.terrain==='hilly'?'hilly':'flat'
 const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:st.distance,elevationGainM:st.gain,terrainType,profileType:null,terrainPercentages:{flat:st.flat,hilly:st.hilly,mountain:st.mountain,cobbled:0},profilePoints},points:base.points.filter(x=>x.pointType==='START'||x.pointType==='FINISH').map(x=>({...x,kmFromStart:x.pointType==='FINISH'?st.distance:0}))}
 const a=runRaceEngine(input),b=candidate(input)
 assert.equal(a.validationPassed,true,st.name)
 assert.equal(b.validationPassed,true,st.name)
 assert.deepEqual(b,a,st.name)
 console.log(JSON.stringify({race:st.race_name,stage:st.name,sourceTerrain:st.terrain,engineTerrain:terrainType,distance:st.distance,points:profilePoints.length,minSegmentKm:Math.min(...profilePoints.slice(1).map((p:any,i:number)=>p.km-profilePoints[i].km)),identical:true}))
}
console.log('PASS 8 existing migration profiles; controlled riders; not historical replay verification')
"""
(p/'existing-profile-regression-local.ts').write_text(s,encoding='utf-8')
print('Extracted 8 existing migration profiles; runner generated')
