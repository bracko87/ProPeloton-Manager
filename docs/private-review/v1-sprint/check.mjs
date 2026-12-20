// Node 24, offline. Only the command resolver is executed. Imports are
// removed so that this test cannot load network code or exercise workers.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import {join} from 'node:path'
import {runInNewContext} from 'node:vm'
import {pins,correct} from './prepare.mjs'
import {execFileSync} from 'node:child_process'
for(const [k,[,,blob]] of Object.entries(pins)){
 const path=join(process.argv[2],k)
 const original=join(path,'original-'+k+'.ts')
 assert.equal(execFileSync('git',['hash-object','--no-filters',original],{encoding:'utf8'}).trim(),blob)
 const before=readFileSync(original,'utf8'),after=readFileSync(join(path,k+'.ts'),'utf8')
 assert.equal(after,correct(before))
 function load(s){
   const code=stripTypeScriptTypes(s.replace(/^import [^;]*? from '[^']+';?$/gm,'')).replace(/^export /gm,'')
   return runInNewContext(code+'\n;({resolve:buildRoadCommandResolution,effort:getGeneralPhaseEffortMultiplier})')
 }
 const a=load(before),b=load(after)
 function resolve(c,terrainType,finishType,cmd,stageFormat='road_race'){
   const stage={terrainType,finishType,stageFormat,distanceKm:120,summitFinish:finishType==='summit_finish'}
   const commands={phase1:'conserve_energy',phase2:'stay_near_front',phase3:'stay_near_front',phase4:cmd}
   const input={stage,points:[],stagePlans:[{teamId:'t',teamTactic:'balanced',riders:[{riderId:'r',stageRole:'sprinter',commands}]}]}
   return JSON.parse(JSON.stringify(c.resolve(input,[{riderId:'r',eligibleToStart:true}])))
 }
 for(const fmt of ['road_race','individual_time_trial','team_time_trial','pair_time_trial','prologue']){
   for(const cmd of ['sprint','final_sprint','follow_team_plan']){
     const args=['flat','flat_finish',cmd,fmt]
     assert.deepEqual(resolve(a,...args),resolve(b,...args))
   }
 }
 for(const [terrain,finish] of [['mountain','flat_finish'],['hilly','flat_finish'],['cobbled','flat_finish'],['mountain','summit_finish'],['hilly','uphill_finish'],['cobbled','cobbled_finish']]){
   const run=(c,cmd)=>resolve(c,terrain,finish,cmd)
   for(const cmd of ['stay_near_front','attack','fight_kom_points','ride_for_stage_result'])
     assert.deepEqual(run(a,cmd),run(b,cmd))
   for(const cmd of ['sprint','final_sprint','follow_team_plan']){
     const phases=run(b,cmd).riders[0].phases
     const old=run(a,cmd).riders[0].phases
     assert.deepEqual(phases.slice(0,3),old.slice(0,3))
     const p=phases[3]
     if(!['sprint','final_sprint'].includes(old[3].resolvedCommand)){
       assert.equal(cmd,'follow_team_plan')
       assert.deepEqual(p,old[3])
       continue
     }
     assert.equal(p.savedCommand,cmd)
     assert.equal(p.commandEffect.performanceModifier,0)
     assert.equal(b.effort(p),a.effort(run(a,'stay_near_front').riders[0].phases[3]))
     assert.equal(p.resolvedCommand,finish==='flat_finish'?old[3].resolvedCommand:'stay_near_front')
     if(finish==='flat_finish')assert.equal(p.commandEffect.roleAdjustedEffortMultiplier,old[3].commandEffect.roleAdjustedEffortMultiplier)
   }
 }
 console.log('PASS',k)
}
