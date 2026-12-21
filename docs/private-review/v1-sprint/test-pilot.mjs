import {testBridge} from './test-bridge.mjs'
import {stripTypeScriptTypes} from 'node:module'
import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
import {read,validate} from './stage-pair.mjs'
import * as p from './pilot-route.ts'
export async function testPilot(worker,enginePath,folder,revision,priorPath,recoveryPath) {
  const ok={stage:p.pilotStage,run:'run',lane:p.pilotLane,revision:p.pilotRevision}
  assert.equal(await p.pilotEnabled('other','run',()=>assert.fail()),false)
  assert.equal(await p.pilotEnabled(p.pilotStage,'run',async()=>({...ok,lane:'original',revision:null})),false)
  assert.equal(await p.pilotEnabled(p.pilotStage,'run',async()=>ok),true)
  for(const diff of [{run:'wrong'},{stage:'wrong'},{lane:'other'},{revision:'wrong'}])
    await assert.rejects(p.pilotEnabled(p.pilotStage,'run',async()=>({...ok,...diff})))
  const cp={selectedEngineLaneV1:p.pilotLane,selectedEngineSourceCommit:p.pilotRevision,terrainPilotRunId:'run'}
  assert.throws(()=>p.checkPilotResume(false,2,'run',cp))
  assert.throws(()=>p.checkPilotResume(true,0,'run',cp))
  for(let i=1;i<=10;i++){
    p.checkPilotResume(true,i,'run',cp)
    assert.throws(()=>p.checkPilotResume(true,i,'retry',cp))
    assert.throws(()=>p.checkPilotResume(true,i,'run',{}))
    assert.throws(()=>p.checkPilotResume(true,i,'run',{...cp,selectedEngineSourceCommit:'different'}))
  }
  const input={race:{raceId:p.pilotRace},stage:{stageId:p.pilotStage,raceId:p.pilotRace,terrainType:'mountain',summitFinish:false,finishType:'flat_finish',stageFormat:'road_race'},riders:[{riderId:'r'}]}
  const roles=async()=>({...ok,roles:{r:'Climber'}})
  await p.bindRoles(input,input,'run',0,roles)
  assert.equal(input.riders[0].terrainSpecialization,'Climber')
  await assert.rejects(p.bindRoles(input,input,'run',1,async()=>({...ok,roles:{r:'TT'}})))
  await assert.rejects(p.bindRoles(input,input,'run',0,async()=>({...ok,roles:{}})))
  for(const changed of [{terrainType:'flat'},{summitFinish:true},{stageId:'other'},{stageFormat:'itt'}])
    await assert.rejects(p.bindRoles({...input,stage:{...input.stage,...changed}},input,'run',0,roles))
  console.log('PASS stage exclusions, frozen specialties, revision and retry checks')

  // Execute the reviewed worker calculation section only. The test substitutes
  // a historical stage identity in the local guard so the original seed and
  // rider IDs stay intact. No HTTP, claim, persistence or submission code runs.
  const core=await import(pathToFileURL(enginePath))
  testBridge(core)
  const prior=await import(pathToFileURL(priorPath))
  const recovery=await import(pathToFileURL(recoveryPath))
  const start=worker.indexOf('const lookupI=')
  const end=worker.indexOf('const blockingPhase78Issues=phase78Acceptance.')
  assert.ok(start>0&&end>start)
  const body=stripTypeScriptTypes('async function calc(step:number,checkpoint:any){'+worker.slice(start,end)+'return {sync:replaySynchronization,accepted:phase78Acceptance.passed};} return next;}')
  const template=readFileSync(new URL('./pilot-route.ts',import.meta.url),'utf8')
  for(const key of ['12','11']){
    const x=read(join(folder,key+'.json'))
    validate(x)
    const src=x.src
    const helper=stripTypeScriptTypes(template.replace(p.pilotStage,src.stage.stageId).replace(p.pilotRace,src.race.raceId)
      .replace(p.pilotRevision,revision)).replace(/^export /gm,'')
    const env={
      stageId:x.id,runId:x.run,supabase:null,
      rpc:async(_,name,args)=>{
        assert.equal(name,'v1_line_route')
        assert.equal(args.p_stage,x.id);assert.equal(args.p_run,x.run);assert.equal(args.p_revision,revision)
        return {stage:x.id,run:x.run,lane:p.pilotLane,revision,roles:x.roles}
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
        assert.equal(state.selectedEngineLaneV1,p.pilotLane)
        assert.equal(state.selectedEngineSourceCommit,revision)
        assert.equal(state.terrainPilotRunId,x.run)
        if(n===7)assert.equal(state.physicalPointCrossingSourceCommit,revision)
      }
      return {step,state}
    }
    const before=await replay(prior)
    const {step,state}=await replay(core)
    for(const field of ['finishResolution','intermediatePointFinalization','roadRaceResolution'])
      assert.deepEqual(state[field],before.state[field],key+' changed '+field)
    if(key==='12'){
      const frames=state.replayTimeline.checkpoints
      assert.equal(before.state.replayTimeline.checkpoints.length-frames.length,2)
      assert.deepEqual(frames.map(f=>f.checkpointIndex),frames.map((_,i)=>i))
    }
    const {sync,accepted}=await step(10,state)
    assert.equal(accepted,true,'Phase 7/8 acceptance failed')
    console.log('Worker replay through step 10',key,sync.synchronized,sync.issues.slice(0,3).map(s=>s.split(':')[0]))
    assert.equal(sync.synchronized,true)
  }
}
