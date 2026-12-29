from pathlib import Path
import json,sys
from importlib.machinery import SourceFileLoader

p=Path(__file__).resolve().parent
policy=SourceFileLoader('kom_review',str(p/'kom-category-review.py')).load_module()
data=json.load(open(sys.argv[1],encoding='utf-8'))
pts=next(r['profilePoints'] for r in data['results'] if abs(r['spacing_m']-100)<1e-6)
for a,b in [(14.6,16.5),(74.8,77.7)]:
    gain=pts[round(b*10)]['elevationM']-pts[round(a*10)]['elevationM']
    cat=policy.category(b-a,gain)
    print(json.dumps(dict(start=a,summit=b,gain=gain,category=cat)))
    assert cat=='4', 'Revised category needs review'
s=(p/'windhoek-large-field-local.ts').read_text(encoding='utf-8')
s=s[:s.index('for(const count of [60,120,180])')]
s+="""
import { buildProductionUniversalRaceOutput } from '../../src/universal-race-engine/buildProductionRaceOutput.ts'
const base=createExpandedFieldInput(60)
const start=base.points.find(x=>x.pointType==='START')!
const sprint=base.points.find(x=>x.pointType==='INTERMEDIATE_SPRINT')!
const kom=base.points.find(x=>x.pointType==='KOM')!
const finish=base.points.find(x=>x.pointType==='FINISH')!
const points=[start,{...kom,pointId:'point-kom-1',kmFromStart:16.5,komCategory:'4' as const},{...sprint,kmFromStart:28.6},{...kom,pointId:'point-kom-2',kmFromStart:77.7,komCategory:'4' as const},{...finish,kmFromStart:100}].map((x,i)=>({...x,sortOrder:i}))
const input:UniversalRaceEngineInput={...base,stage:{...base.stage,distanceKm:100,elevationGainM:data.reference_ascent_m,terrainType:'hilly',profileType:null,terrainPercentages:{flat:71.5,hilly:28.3,mountain:0.2,cobbled:0},profilePoints:profile.profilePoints},points}
const result=runRaceEngine(input)
assert.equal(result.validationPassed,true)
assert.equal(result.terrain.maximumImportantGradient,4.965)
const battles=result.intermediatePointBattles.battles
assert.equal(battles.length,3)
for(const point of points.slice(1,4)){
 const b=battles.find(x=>x.pointId===point.pointId)
 assert.ok(b,point.pointId)
 assert.deepEqual(b.rankings.slice(0,point.pointsScheme.length).map(x=>x.pointsAwarded),point.pointsScheme)
 assert.deepEqual(b.rankings.slice(0,point.timeBonusSeconds.length).map(x=>x.bonusSecondsAwarded),point.timeBonusSeconds)
 assert.equal(new Set(b.rankings.map(x=>x.riderId)).size,b.rankings.length)
 console.log(JSON.stringify({point:point.pointId,km:point.kmFromStart,category:point.komCategory,awards:b.rankings.slice(0,point.pointsScheme.length).map(x=>({rider:x.riderId,points:x.pointsAwarded,bonus:x.bonusSecondsAwarded}))}))
}
const finishRows=buildProductionUniversalRaceOutput(input,result).publication.pointResults.filter(x=>x.pointId===finish.pointId).sort((a,b)=>a.rank-b.rank)
assert.deepEqual(finishRows.map(x=>x.pointsAwarded),finish.pointsScheme)
assert.deepEqual(finishRows.map(x=>x.riderId),result.finishResolution.classification.filter(x=>x.status==='finished').slice(0,finish.pointsScheme.length).map(x=>x.riderId))
assert.equal(result.intermediatePointFinalization.synchronization.synchronized,true)
assert.deepEqual(runRaceEngine(input),result)
console.log(JSON.stringify({validationPassed:true,intermediatePoints:result.intermediatePointBattles.totalPointsAwarded,intermediateBonus:result.intermediatePointBattles.totalBonusSecondsAwarded,finishAwards:finishRows,deterministic:true,production_status:'NOT_APPROVED'},null,2))
"""
(p/'windhoek-final-integration-local.ts').write_text(s,encoding='utf-8')
print('Checkpoint scoring runner generated')
