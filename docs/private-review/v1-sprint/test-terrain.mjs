import {terrainPercent} from './terrain.ts'
import {pins,correct} from './prepare.mjs'
import {balance} from './balance.mjs'
import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {stripTypeScriptTypes} from 'node:module'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'
function test(fn){
  function pct(type,role,climbing=80,event='selection',fmt='road_race'){
    return fn({terrainType:type,finishType:'flat_finish',summitFinish:false,stageFormat:fmt},
      {climbing,terrainSpecialization:role},event)
  }
  for(const r of ['Sprinter','Climber','TT','Domestique','All-rounder','Breakaway','Leader']){
    assert.equal(pct('flat',r,80,'sprint'),r==='Sprinter'?5:0)
    assert.equal(pct('flat',r),0)
    assert.equal(pct('hilly',r),r==='Climber'?3:r==='All-rounder'?4:0)
    assert.equal(pct('cobbled',r),0)
    for(const terrain of ['mountain','hilly','cobbled'])assert.equal(pct(terrain,r,80,'sprint'),0)
    for(const fmt of ['individual_time_trial','team_time_trial','pair_time_trial','prologue']){
      assert.equal(pct('flat',r,80,'sprint',fmt),0)
      assert.equal(pct('mountain',r,80,'selection',fmt),0)
    }
  }
  for(const [climb,bonus] of [[59,-9],[60,-6],[64,-6],[65,-3],[69,-3],[70,0],[74,0],[75,2],[79,2],[80,4],[89,4],[90,6]]){
    assert.equal(pct('mountain','Climber',climb),7+bonus)
    assert.equal(pct('mountain','All-rounder',climb),climb>=75?3+bonus:Math.min(0,bonus))
    assert.equal(pct('mountain','Sprinter',climb),-8+Math.min(0,bonus))
    assert.equal(pct('mountain','Leader',climb),Math.min(0,bonus))
  }
}
test(terrainPercent)
for(const k of Object.keys(pins)){
  const read=name=>readFileSync(join(process.argv[2],k,name+'.ts'),'utf8')
  const original=read('original-'+k)
  assert.equal(correct(original),read(k))
  const source=balance(read(k))
  const plain=stripTypeScriptTypes(source.replace(/^import [^;]*? from '[^']+';?$/gm,'')).replace(/^export /gm,'')
  test(runInNewContext(plain+'\n;terrainPercent'))
  console.log('PASS terrain',k)
}

import {terrainFinish} from './finish.mjs'
for(const k of Object.keys(pins)){
  const source=terrainFinish(balance(readFileSync(join(process.argv[2],k,k+'.ts'),'utf8')))
  const plain=stripTypeScriptTypes(source.replace(/^import [^;]*? from '[^']+';?$/gm,'')).replace(/^export /gm,'')
  const c=runInNewContext(plain+'\n;({terrainPercent,finishSprintComponent,buildRoadCommandResolution,scoreRoadFinishRider})')
  test(c.terrainPercent)
  for(const role of ['Sprinter','Climber','TT','Domestique','All-rounder','Breakaway','Leader',undefined]){
    for(const terrainType of ['flat','mountain','hilly','cobbled']){
      const stage={terrainType,stageFormat:'road_race',finishType:'flat_finish',distanceKm:140,summitFinish:false}
      const rider={riderId:'r',teamId:'t',terrainSpecialization:role,sprint:90,climbing:70,
        morale:75,flat:70,raceIQ:75,endurance:70,resistance:65,fatigueBeforeStage:0}
      const eligible=terrainType==='flat'&&role==='Sprinter'
      assert.equal(c.finishSprintComponent(stage,rider),terrainType==='mountain'?80:terrainType==='hilly'?85:90)
      for(const saved of ['sprint','final_sprint','follow_team_plan','attack']){
        const commands={phase1:'conserve_energy',phase2:'stay_near_front',phase3:'stay_near_front',phase4:saved}
        const plan={teamId:'t',teamTactic:'sprint_control',riders:[{riderId:'r',stageRole:'sprinter',commands}]}
        const input={stage,riders:[rider],stagePlans:[plan],points:[]}
        const p=c.buildRoadCommandResolution(input,[{riderId:'r',eligibleToStart:true}]).riders[0].phases[3]
        assert.equal(p.savedCommand,saved)
        if(saved==='attack')continue
        if(!eligible){
          assert.ok(!['sprint','final_sprint'].includes(p.resolvedCommand))
          if(saved!=='follow_team_plan')assert.equal(p.commandEffect.performanceModifier,0)
        }else if(saved!=='follow_team_plan') assert.ok(['sprint','final_sprint'].includes(p.resolvedCommand))
        const score=n=>c.scoreRoadFinishRider(input,rider,{energyAtFinish:60},'sprinter',p,{suitabilityScore:80},n,30).score
        assert.ok(Number.isFinite(score(0)))
        assert.equal(score(5)>score(0),eligible)
      }
    }
  }
  console.log('PASS command and finish',k)
}
