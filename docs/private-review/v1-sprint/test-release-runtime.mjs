import {testBridge} from './test-bridge.mjs'
import {stripTypeScriptTypes} from 'node:module'
import {readFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
import {read,validate} from './stage-pair.mjs'
const folder=resolve(process.argv[2])
const packageRoot=resolve(process.argv[3])
const keys=process.argv.slice(4)
assert.ok(keys.length,'Supply fixture numbers explicitly')
const manifest=JSON.parse(readFileSync(join(packageRoot,'manifest.json'),'utf8'))
assert.equal(manifest.enabled,false)
const revision=manifest.revision
const worker=readFileSync(join(packageRoot,'candidate/supabase/functions/universal-race-stage-safe-resume/index.ts'),'utf8')
const enginePath=join(packageRoot,'candidate/supabase/functions/universal-race-stage-safe-resume/line.ts')
const recoveryPath=join(packageRoot,'build/recovery.mjs')
async function run(){
  const core=await import(pathToFileURL(enginePath))
  testBridge(core)
  
  const recovery=await import(pathToFileURL(recoveryPath))
  const start=worker.indexOf('const lookupI=')
  const end=worker.indexOf('const blockingPhase78Issues=phase78Acceptance.')
  assert.ok(start>0&&end>start)
  const body=stripTypeScriptTypes('async function calc(step:number,checkpoint:any){'+worker.slice(start,end)+'return {sync:replaySynchronization,accepted:phase78Acceptance.passed};} return next;}')
  const template=readFileSync(join(packageRoot,'candidate/supabase/functions/universal-race-stage-safe-resume/release-route.ts'),'utf8')
  for(const key of keys){
    const x=read(join(folder,key+'.json'))
    validate(x)
    const src=x.src
    const helper=stripTypeScriptTypes(template).replace(/^export /gm,'')
    const env={
      stageId:x.id,runId:x.run,supabase:null,
      rpc:async(_,name,args)=>{
        assert.equal(name,'version_i_run_route')
        assert.equal(args.p_stage,x.id);assert.equal(args.p_run,x.run);assert.equal(args.p_revision,revision)
        return {stage:x.id,run:x.run,lane:'v1_terrain_i',revision,roles:x.roles}
      },
      buildInput:async()=>({input:structuredClone(src)}),
      acceptedCore:{},pointCrossingBaselineCore:{},terrainCore:core,
      isBreakawayOfficialPilotStageV1:()=>false,selectMountainEngineLaneV1:()=>'baseline_universal',
      MANDATORY_OCTOBER_MOUNTAIN_PILOT_IDS:new Set(),MANDATORY_BREAKAWAY_PILOT_IDS:new Set(),
      ...recovery,heartbeat:async()=>{},isRecoverableReplayOnlyIssue:()=>false,POINT_CROSSING_SOURCE_COMMIT:'baseline',
      PILOT_POINT_CROSSING_SOURCE_COMMIT:'old',text:v=>String(v??''),
      finite:(v,d=0)=>Number.isFinite(Number(v))?Number(v):d,console:{log:()=>{}},
    }
    async function replay(terrainCore){
      env.terrainCore=terrainCore
      const step=Function(...Object.keys(env),helper+'\n'+body+'\nreturn calc')(...Object.values(env))
      let state={}
      for(let n=0;n<10;n++){
        let lastCursor=0
        do {
          state=JSON.parse(JSON.stringify(await step(n,state)))
          if(n!==9||!state.step9ReplayCursor)break
          assert.ok(state.step9ReplayCursor>lastCursor)
          lastCursor=state.step9ReplayCursor
        } while(true)
        assert.equal(state.selectedEngineLaneV1,'v1_terrain_i')
        assert.equal(state.selectedEngineSourceCommit,revision)
        assert.equal(state.terrainPilotRunId,x.run)
        if(n===7)assert.equal(state.physicalPointCrossingSourceCommit,revision)
      }
      return {step,state}
    }
    const {step,state}=await replay(core)
    const {sync,accepted}=await step(10,state)
    assert.equal(accepted,true,'Phase 7/8 acceptance failed')
    console.log('Worker replay through step 10',key,sync.synchronized,sync.issues.slice(0,3).map(s=>s.split(':')[0]))
    assert.equal(sync.synchronized,true,key+' replay synchronization failed')
  }
}

await run()
console.log('PASS selected offline worker fixtures; no persistence or deployment')
