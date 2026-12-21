import {pins,correct} from './prepare.mjs'
import {balance} from './balance.mjs'
import {terrainFinish} from './finish.mjs'
import {finishH} from './finish-h.mjs'
import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {stripTypeScriptTypes} from 'node:module'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'
const names=['FlatSprint','ReducedGroupSprint','HillFinish','SummitFinish'].map(s=>'scoreUniversal'+s+'Rider')
function load(source){
  const js=stripTypeScriptTypes(source.replace(/^import [^;]*? from '[^']+';?$/gm,'')).replace(/^export /gm,'')
  return runInNewContext(js+'\n;({terrainPercent,'+names.join(',')+'})')
}
const base={
 riderId:'r',phase4FinishRank:2,remainingEnergy:62,readinessScore:73,suitabilityScore:80,
 raceSharpness:78,phase4Command:'stay_near_front',teamSupportReceived:2,leadOutSupportReceived:3,
 climbingSkill:80,sprintSkill:74,enduranceSkill:77,resistanceSkill:79,fatigueBeforeStage:8,
 preparation:{inStageEnergyCostMultiplier:1},successfulAttackTimingFraction:null,
}
for(const k of Object.keys(pins)){
  const src=readFileSync(join(process.argv[2],k,'original-'+k+'.ts'),'utf8')
  const g=terrainFinish(balance(correct(src)))
  const h=finishH(g)
  assert.throws(()=>finishH(h))
  const G=load(g),H=load(h)
  for(const [terrainType,role,pct] of [['flat','Sprinter',0],['hilly','All-rounder',4],
      ['hilly','Climber',3],['mountain','Climber',11],['mountain','All-rounder',7],
      ['mountain','Sprinter',-8],['mountain','Leader',0],['cobbled','Climber',0]]){
    const stage={stageFormat:'road_race',terrainType,finishType:'flat_finish',summitFinish:false}
    const rider={terrainSpecialization:role,climbing:80}
    assert.equal(H.terrainPercent(stage,rider,'selection'),pct)
    const context={...base,flatSprintPercent:H.terrainPercent(stage,rider,'sprint')}
    for(const [index,name] of names.entries()){
      const args=['fixed',3,8]
      const before=G[name](context,...args)
      const after=H[name]({...context,finishTerrainPercent:pct},...args)
      assert.ok(Number.isFinite(after.finishScore))
      assert.equal(JSON.stringify(before),JSON.stringify(H[name](context,...args)))
      const {skill,...rest}=before.components
      const {skill:updated,...other}=after.components
      assert.equal(JSON.stringify(rest),JSON.stringify(other))
      const weight=index<2?skill:index===2?80*0.38:80*0.42
      assert.ok(Math.abs((updated-skill)-weight*pct/100)<0.000002)
      assert.ok(Math.abs(after.finishScore-before.finishScore-(updated-skill))<0.000002)
    }
  }
  console.log('PASS H finish scores',k)
}
