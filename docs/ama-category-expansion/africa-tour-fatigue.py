from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-bulk-engine-local.ts').read_text(encoding='utf-8')
s=s.replace('runRaceEngine.gradient-candidate.ts','runRaceEngine.catch-candidate.ts')
s=s[:s.index('const stages=JSON.parse')]
s+="""
import { raceNight } from '../../src/lib/server/fatigueLongTourCalibration.mjs'
const all=[...JSON.parse(readFileSync(process.argv[2],'utf8')),...JSON.parse(readFileSync(process.argv[4],'utf8'))]
const ids=['NEW-014','NEW-035','NEW-056','NEW-066','NEW-077','NEW-088','NEW-099','NEW-110','NEW-121']
const rows:any[]=[]
for(const id of ids){
 const stages=all.filter(s=>s.race_id===id).sort((a,b)=>a.stage-b.stage)
 assert.equal(stages.length,['NEW-014','NEW-035','NEW-056','NEW-077'].includes(id)?3:2)
 const base=createExpandedFieldInput(60)
 const fatigue=new Map(base.riders.map(r=>[r.riderId,10]))
 const prior=new Map<string,any>(), eliminated=new Set<string>()
 for(const s of stages){
 const stageId=id+'-S'+s.stage
 const input:UniversalRaceEngineInput={...structuredClone(base),engine:{...base.engine,deterministicSeed:stageId},race:{raceId:id,raceType:'stage_race',stageCount:stages.length},stage:{...base.stage,raceId:id,stageId,stageNumber:s.stage,distanceKm:s.distanceKm,elevationGainM:s.elevationGainM,terrainType:s.terrainType,profileType:null,finishType:s.finish_characteristic==='uphill'?'uphill_finish':'flat_finish',summitFinish:false,terrainPercentages:s.terrainPercentages,profilePoints:s.profilePoints},points:base.points.filter(x=>x.pointType!=='KOM').map(x=>({...x,stageId,pointId:stageId+'-'+x.pointId,kmFromStart:x.pointType==='START'?0:x.pointType==='FINISH'?s.distanceKm:s.sprint_km})),riders:base.riders.map(r=>{const f=fatigue.get(r.riderId)!;return {...r,fatigueBeforeStage:f,startStamina:Math.max(1,100-f*.5),availabilityStatus:f>=60?'not_fully_fit':'fit',startStatus:eliminated.has(r.riderId)?'dns':'starter',...(prior.has(r.riderId)?{previousStage:prior.get(r.riderId)}:{})}})}
 const result=runRaceEngine(input)
 assert.equal(result.validationPassed,true,stageId)
 assert.deepEqual(runRaceEngine(input),result)
 const finished=result.finishResolution.classification.filter(x=>x.status==='finished')
 assert.ok(finished.length>0,stageId)
 assert.ok(finished.every(x=>!eliminated.has(x.riderId)),stageId)
 const before=input.riders.filter(r=>!eliminated.has(r.riderId)).map(r=>r.fatigueBeforeStage)
 for(const r of input.riders){
 if(eliminated.has(r.riderId))continue
 const u=result.postStageUpdate.riderUpdates.find(x=>x.riderId===r.riderId)
 assert.ok(u,stageId+':'+r.riderId)
 if(u.finishStatus!=='finished'){eliminated.add(r.riderId);continue}
 assert.ok(u.writeEligible)
 assert.ok(u.fatigueAfterStage>=0&&u.fatigueAfterStage<=100)
 const next=raceNight(u.fatigueAfterStage,{recovery:r.recovery,morale:r.morale,doctor:0})
 assert.ok(Number.isFinite(next)&&next>=0&&next<=100)
 fatigue.set(r.riderId,next)
 prior.set(r.riderId,{stageId,stageStatus:'finished',finishStamina:u.finishEnergy,fatigueAfterStage:u.fatigueAfterStage,fatigueGain:u.appliedFatigueGain,daysSincePreviousStage:1})
 }
 const row={stageId,passed:true,starters:before.length,finishers:finished.length,eliminated:eliminated.size,meanStartFatigue:before.reduce((a,b)=>a+b,0)/before.length,meanNextFatigue:finished.reduce((a,b)=>a+fatigue.get(b.riderId)!,0)/finished.length}
 rows.push(row);console.log(JSON.stringify(row))
 }
}
assert.equal(rows.length,22)
writeFileSync(process.argv[3],JSON.stringify(rows,null,2))
console.log(JSON.stringify({tours:ids.length,stages:rows.length,passed:rows.length,production_status:'NOT_APPROVED'}))
"""
(p/'africa-tour-fatigue-local.ts').write_text(s,encoding='utf-8')
print('African tour fatigue runner generated')
