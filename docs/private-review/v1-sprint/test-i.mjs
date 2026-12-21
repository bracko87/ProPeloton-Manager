import {pins,correct} from './prepare.mjs'
import {balance} from './balance.mjs'
import {terrainFinish} from './finish.mjs'
import {finishH} from './finish-h.mjs'
import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {stripTypeScriptTypes} from 'node:module'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'
import {variantI} from './variant-i.mjs'

function load(source,extra=''){
  const js=stripTypeScriptTypes(source.replace(/^import [^;]*? from '[^']+';?$/gm,'')).replace(/^export /gm,'')
  return runInNewContext(js+'\n;({finishSprintComponent,terrainPercent'+extra+'})')
}
for(const k of Object.keys(pins)){
  const src=readFileSync(join(process.argv[2],k,'original-'+k+'.ts'),'utf8')
  const h=finishH(terrainFinish(balance(correct(src))))
  const candidate=variantI(h)
  assert.throws(()=>variantI(candidate))
  const H=load(h),I=load(candidate,',hillyFinishPercent,chaseParticipationI')
  const flat={stageFormat:'road_race',terrainType:'flat',finishType:'flat_finish',summitFinish:false}
  const hill={...flat,terrainType:'hilly'}
  const rider={sprint:80,climbing:70,resistance:72,endurance:82}
  assert.equal(I.chaseParticipationI(flat,.25,2,0),.5)
  for(const a of [0,.25,.5,1]){
    for(const [teams,ordered] of [[0,0],[1,0],[4,1]])assert.equal(I.chaseParticipationI(flat,a,teams,ordered),a)
    if(a===0||a===1)assert.equal(I.chaseParticipationI(flat,a,3,0),a)
    assert.equal(I.chaseParticipationI(hill,a,3,0),a)
  }
  assert.equal(I.finishSprintComponent(hill,rider),75.7)
  for(const role of ['Sprinter','Climber','All-rounder','TT','Leader','Breakaway','Domestique',undefined]){
    const r={...rider,terrainSpecialization:role}
    for(const finishType of ['flat_finish','uphill_finish']){
      const stage={...hill,finishType}
      assert.equal(I.hillyFinishPercent(stage,r),role==='Climber'?12:role==='All-rounder'?15:0)
    }
    for(const stage of [flat,{...flat,terrainType:'mountain'},{...hill,terrainType:'mountain',summitFinish:true,finishType:'summit_finish'},
      {...flat,stageFormat:'team_time_trial'},{...flat,stageFormat:'individual_time_trial'},
      {...hill,stageFormat:'prologue'},{...flat,terrainType:'cobbled'},{...flat,finishType:'uphill_finish'}]){
      assert.equal(I.hillyFinishPercent(stage,r),H.terrainPercent(stage,r,'selection'))
      assert.equal(I.finishSprintComponent(stage,r),H.finishSprintComponent(stage,r))
      if(stage!==flat)assert.equal(I.chaseParticipationI(stage,.25,2,0),.25)
    }
  }
  console.log('PASS I chase and hilly scoring',k)
}
