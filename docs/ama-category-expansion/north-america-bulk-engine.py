from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'windhoek-large-field-local.ts').read_text(encoding='utf-8')
s=s[:s.index('const data=JSON.parse')]
s+="""
import { buildProductionUniversalRaceOutput } from '../../src/universal-race-engine/buildProductionRaceOutput.ts'
import { writeFileSync } from 'node:fs'
const stages=JSON.parse(readFileSync(process.argv[2],'utf8'))
assert.equal(stages.length,22)
const rows:any[]=[]
const schemes:Record<string,number[]>={'4':[5,3,2,1],'3':[10,6,4,2,1],'2':[15,10,6,4,2,1],'1':[20,15,10,6,4,2,1],HC:[25,20,15,10,6,4,2,1]}
for(const s of stages){
 const key=s.race_id+'-S'+s.stage
 try{
 const base=createExpandedFieldInput(60)
 const start=base.points.find(x=>x.pointType==='START')!
 const sprint=base.points.find(x=>x.pointType==='INTERMEDIATE_SPRINT')!
 const kom=base.points.find(x=>x.pointType==='KOM')!
 const finish=base.points.find(x=>x.pointType==='FINISH')!
 const points=[{...start,kmFromStart:0},{...sprint,kmFromStart:s.sprint_km},...s.kom_candidates.map((c:any,i:number)=>({...kom,pointId:'kom-'+i,kmFromStart:c.km,komCategory:c.category,pointsScheme:schemes[c.category],timeBonusSeconds:[]})),{...finish,kmFromStart:s.distanceKm}].sort((a,b)=>a.kmFromStart-b.kmFromStart).map((x,i)=>({...x,sortOrder:i}))
 const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:s.distanceKm,elevationGainM:s.elevationGainM,terrainType:s.terrainType,profileType:null,finishType:s.finishType,terrainPercentages:s.terrainPercentages,profilePoints:s.profilePoints},points}
 const result=runRaceEngine(input)
 assert.equal(result.validationPassed,true)
 const battles=result.intermediatePointBattles.battles
 assert.equal(battles.length,points.length-2)
 for(const point of points.slice(1,-1)){
  const b=battles.find(x=>x.pointId===point.pointId)
  assert.ok(b,point.pointId)
  assert.deepEqual(b.rankings.slice(0,point.pointsScheme.length).map(x=>x.pointsAwarded),point.pointsScheme)
  assert.deepEqual(b.rankings.slice(0,point.timeBonusSeconds.length).map(x=>x.bonusSecondsAwarded),point.timeBonusSeconds)
  assert.equal(new Set(b.rankings.map(x=>x.riderId)).size,b.rankings.length)
 }
 const finished=result.finishResolution.classification.filter(x=>x.status==='finished')
 assert.ok(finished.length>0)
 const awards=buildProductionUniversalRaceOutput(input,result).publication.pointResults.filter(x=>x.pointId===finish.pointId).sort((a,b)=>a.rank-b.rank)
 assert.deepEqual(awards.map(x=>x.pointsAwarded),finish.pointsScheme.slice(0,finished.length))
 assert.deepEqual(awards.map(x=>x.riderId),finished.slice(0,finish.pointsScheme.length).map(x=>x.riderId))
 assert.equal(result.intermediatePointFinalization.synchronization.synchronized,true)
 assert.deepEqual(runRaceEngine(input),result)
 rows.push({key,passed:true,finished:finished.length,terrain:result.terrain,difficulty:result.difficulty,checkpoints:battles.length,deterministic:true})
 }catch(e){rows.push({key,passed:false,error:String(e)})}
 console.log(JSON.stringify({key,passed:rows.at(-1).passed,error:rows.at(-1).error}))
}
writeFileSync(process.argv[3],JSON.stringify(rows,null,2))
const passed=rows.filter(x=>x.passed).length
console.log(JSON.stringify({stages:rows.length,passed,failed:rows.length-passed,production_status:'NOT_APPROVED'}))
if(passed!==rows.length)process.exitCode=1
"""
(p/'north-america-bulk-engine-local.ts').write_text(s,encoding='utf-8')
print('North American bulk race engine runner generated')
