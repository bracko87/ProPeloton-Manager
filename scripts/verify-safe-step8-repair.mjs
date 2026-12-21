import assert from 'node:assert/strict'
import { build } from 'esbuild'
import { execFileSync } from 'node:child_process'
import { readFileSync, mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, posix } from 'node:path'
import { pathToFileURL } from 'node:url'

const raw='https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/'
const worker='supabase/functions/universal-race-stage-safe-resume/index.ts'
const oldPin='40ca4370b570896c79c5eb2b5fc8505c34de1cc2'
const clock='92de26698126e646f6ecc4ae74455bfc831e66c2'
const correctedBase='10aa4634882d0c8619a65c03595b960bde1c3996'
const correctedPilot='8decec6c4b7d1faf8045933a8086d2d27f8f38f3'
const gitRead=(sha,file)=>execFileSync('git',['show',sha+':'+file],{encoding:'utf8',maxBuffer:24*1024*1024})
const parse=url=>{
  const m=url.slice(raw.length).match(/^([a-f0-9]{40})\/(.+)$/)
  assert.ok(m,'Unpinned source: '+url)
  return {sha:m[1],file:m[2]}
}
const pinnedPlugin={name:'exact-pins-and-isolated-io',setup(b){
  b.onResolve({filter:/^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\//},a=>{
    parse(a.path)
    return {path:a.path,namespace:'pinned'}
  })
  b.onResolve({filter:/^\./,namespace:'pinned'},a=>{
    const {sha,file}=parse(a.importer)
    return {path:raw+sha+'/'+posix.normalize(posix.join(posix.dirname(file),a.path)),namespace:'pinned'}
  })
  b.onLoad({filter:/.*/,namespace:'pinned'},a=>{
    const {sha,file}=parse(a.path)
    return {contents:gitRead(sha,file),loader:file.endsWith('.ts')?'ts':'js'}
  })
  b.onResolve({filter:/^(npm:|https:\/\/cdn\.jsdelivr\.net\/)/},a=>({path:a.path,namespace:'blocked-io'}))
  b.onLoad({filter:/.*/,namespace:'blocked-io'},()=>({contents:'export const createClient=()=>{throw Error("Network client forbidden")}; export const readMessage=()=>{throw Error("Unexpected encryption")}; export const decrypt=readMessage;',loader:'js'}))
}}
const dir=mkdtempSync(join(tmpdir(),'pol-real-worker-'))
async function compile(source,name) {
  // Replace only input I/O and HTTP registration; execute the actual production
  // checkpoint calculation, source selection, serialization and RPC call sites.
  const call='await buildInput(supabase,stageId,runId)'
  assert.equal(source.split(call).length,2)
  const entry=source.replace(call,'await (globalThis as any).__polTestInput()')
  const boundary=entry.indexOf('Deno.serve(')
  assert.ok(boundary>0)
  const file=join(dir,name+'.mjs')
  await build({stdin:{contents:entry.slice(0,boundary)+'\nexport {executeStep};',loader:'ts',resolveDir:process.cwd()},outfile:file,bundle:true,platform:'node',format:'esm',plugins:[pinnedPlugin],logLevel:'error'})
  return (await import(pathToFileURL(file).href)).executeStep
}
async function fixture() {
  const file=join(dir,'fixture.mjs')
  await build({entryPoints:['src/universal-race-engine/pointCrossingLaneFixture.ts'],outfile:file,bundle:true,platform:'node',format:'esm',plugins:[pinnedPlugin],logLevel:'error'})
  return import(pathToFileURL(file).href)
}
function makeInput(f,lane,count){
  const source=count===0?f.createSuccessfulOpeningEscapeInput():f.createExpandedFieldInput(count)
  const id=lane==='experimental_breakaway_v1'?'5523cf76-8fd4-4a12-ab28-7f285c9829ff':lane==='experimental_mountain_v1'?'62c7ca62-b6aa-470f-bf32-0822f64849c0':source.stage.stageId
  return {...source,stage:{...source.stage,stageId:id,...(lane==='experimental_mountain_v1'?{
    terrainType:'mountain',profileType:'climber',finishType:'summit_finish',elevationGainM:2400,summitFinish:true,
    terrainPercentages:{flat:20,hilly:25,mountain:55,cobbled:0},profilePoints:[{km:0,elevationM:200},{km:35,elevationM:1200},{km:55,elevationM:350},{km:90,elevationM:1300},{km:105,elevationM:800},{km:120,elevationM:2000}],
  }:{})},points:source.points.map(p=>({...p,stageId:id}))}
}
async function steps(execute,input,from=0,to=8,serialized='{}',expectedPin){
  globalThis.__polTestInput=async()=>({input,scenario:false})
  let saved=serialized, nextStep=from, chunks=[], submitted=null, completed=0
  const fake={rpc:async(name,a)=>{
    let data
    switch(name){
      case 'universal_race_stage_survival_heartbeat_v1': data={}; break
      case 'universal_race_stage_save_safe_step_v2': saved=a.p_checkpoint_text; nextStep=a.p_next_step; data={status:'saved'}; break
      case 'universal_race_stage_write_checkpoint_chunk_v1': assert.equal(a.p_chunk_index,chunks.length); chunks.push(a.p_chunk_text); data={status:'saved_chunk'}; break
      case 'universal_race_stage_finalize_checkpoint_chunks_v1': assert.equal(a.p_chunk_count,chunks.length); saved=chunks.join(''); chunks=[]; nextStep=a.p_next_step; data={status:'saved'}; break
      case 'universal_race_stage_prepare_checkpoint_shards_v1': data={status:'prepared'}; break
      case 'universal_race_stage_submit_chunked_calculation_v1':
        assert.equal(a.p_chunk_count,chunks.length)
        assert.equal(submitted,null,'Duplicate publication')
        submitted=JSON.parse(chunks.join('')); chunks=[]
        assert.equal(submitted.universalResult.stageId,input.stage.stageId)
        assert.equal(submitted.verification.primarySourceCommit,expectedPin)
        data={status:'submitted'}; break
      case 'universal_race_stage_complete_safe_mode_v2':
        assert.ok(submitted,'Completed before submission'); completed++; data={status:'completed'}; break
      default: throw Error('Unexpected isolated RPC '+name)
    }
    return {data,error:null}
  }}
  let invocations=0
  for(let step=from;step<=to;step=nextStep){
    assert.ok(++invocations<100,'Checkpoint did not progress')
    assert.equal(nextStep,step)
    const start=performance.now()
    const result=await execute(fake,{stage_id:input.stage.stageId,simulation_run_id:'pol-test',lease_token:'pol-test',step,checkpoint_text:saved})
    if(step===10){
      assert.equal(result.status,'completed')
      assert.equal(completed,1)
      assert.ok(submitted)
      assert.equal(submitted.universalResult.stageId,input.stage.stageId)
      assert.equal(submitted.universalResult.raceId,input.race.raceId)
      assert.equal(submitted.calculationSurvival.sourceCommit,expectedPin)
      const u=submitted.universalResult
      assert.ok(u.replayTimeline.checkpoints.length>=2)
      // The worker's atomic visibility guard deliberately delays display
      // until all scoring riders cross; an absent award at the leader's
      // point-marker is valid, an absent final award is not.
      const rankingRows=rows=>rows.filter(r=>r.pointsAwarded>0||r.bonusSecondsAwarded>0).map(r=>[r.riderId,r.rank,r.pointsAwarded,r.bonusSecondsAwarded]).sort((a,b)=>a[1]-b[1])
      for(const battle of u.intermediatePointBattles.battles){
        const point=input.points.find(p=>p.pointId===battle.pointId)
        if(!point||point.isFinishPoint||Math.abs(point.kmFromStart-input.stage.distanceKm)<=0.25)continue
        const expected=rankingRows(battle.rankings)
        const markerIndex=u.replayTimeline.checkpoints.findIndex(f=>f.checkpointId.endsWith('|replay|point-'+battle.pointId))
        const appearances=u.replayTimeline.checkpoints.flatMap((f,i)=>f.intermediateResults.filter(e=>e.pointId===battle.pointId).map(event=>({i,event})))
        assert.ok(appearances.length>0,'Missing submitted replay award: '+battle.pointId)
        assert.ok(appearances.every(({i})=>i>=markerIndex),'Premature point publication: '+battle.pointId)
        for(const {event} of appearances)assert.deepEqual(rankingRows(event.rankings),expected)
        assert.deepEqual(rankingRows(submitted.publication.pointResults.filter(r=>r.pointId===battle.pointId)),expected,'Official point rows mismatch: '+battle.pointId)
      }
      console.log('PASS isolated complete output submission',JSON.stringify({lane:submitted.verification.engineLaneV1,riders:input.riders.length,bytes:Buffer.byteLength(JSON.stringify(submitted)),ms:Math.round(performance.now()-start)}))
      return {saved,submitted}
    }
    assert.equal(result.status,'step_completed')
    assert.ok(nextStep===step+1 || (step===8 || step===9) && nextStep===step,'Unexpected step progression')
    const c=JSON.parse(saved)
    assert.equal(c.selectedEngineSourceCommit,expectedPin,'source switched on resume')
    if(step===7 && [correctedBase,correctedPilot].includes(expectedPin)){
      assert.equal(c.physicalPointCrossingSourceCommit,expectedPin)
      for(const battle of c.provisionalIntermediatePointBattles.battles){
        if(battle.pointType==='KOM' && Math.abs(battle.kmFromStart-input.stage.distanceKm)<=0.25)continue
        const plan=c.intermediatePointPlan.points.find(p=>p.pointId===battle.pointId)
        const order=new Map(plan.candidates.map(c=>[c.riderId,c.crossingGroupOrder]))
        const ranks=battle.rankings.map(r=>order.get(r.riderId))
        assert.ok(ranks.every(Number.isInteger))
        assert.ok(ranks.every((v,i)=>!i||v>=ranks[i-1]))
      }
    }
    if(step===8 && nextStep===9 && [correctedBase,correctedPilot].includes(expectedPin)){
      for(const battle of c.intermediatePointBattles.battles){
        const marker=c.replayTimeline.checkpoints.find(f=>f.checkpointId.endsWith('|replay|point-'+battle.pointId))
        if(!marker)continue
        const event=marker.intermediateResults.find(e=>e.pointId===battle.pointId)
        assert.ok(event,'Missing saved replay award')
        assert.deepEqual(event.rankings.map(r=>[r.riderId,r.rank,r.pointsAwarded]),battle.rankings.map(r=>[r.riderId,r.rank,r.pointsAwarded]))
      }
    }
    const mem=process.memoryUsage()
    console.log('WORKER_PROFILE',JSON.stringify({lane:c.selectedEngineLaneV1,step,riders:input.riders.length,ms:Math.round(performance.now()-start),checkpointBytes:Buffer.byteLength(saved),heapMiB:Math.round(mem.heapUsed/1048576),rssMiB:Math.round(mem.rss/1048576)}))
  }
  return saved
}
try{
  const f=await fixture()
  const current=await compile(readFileSync(worker,'utf8'),'candidate')
  const previous=await compile(gitRead(oldPin,worker),'old')
  const beforeRepair=await compile(gitRead('16c0ecd5',worker),'beforeRepair')
  for(const lane of ['baseline_universal','experimental_mountain_v1','experimental_breakaway_v1']){
    const input=makeInput(f,lane,12)
    const expected=lane==='baseline_universal'?correctedBase:correctedPilot
    const saved=JSON.parse(await steps(current,input,0,8,'{}',expected))
    assert.equal(saved.selectedEngineLaneV1,lane)
    const before=await steps(previous,input,0,4,'{}',clock)
    const a=JSON.parse(await steps(previous,input,5,7,before,clock))
    const b=JSON.parse(await steps(current,input,5,7,before,clock))
    assert.deepEqual(b,a,'Historical checkpoint result changed across worker update')
    console.log('PASS actual worker checkpoint steps 0-8 and unchanged old resume 5-7:',lane)
  }
  // Compare identical serialized inputs and the full original worker. Never
  // downgrade a hard publication gate or treat a shared failure as success.
  for(const [lane,count] of [['baseline_universal',98],['baseline_universal',72],['baseline_universal',12],['experimental_mountain_v1',12],['experimental_breakaway_v1',12]]){
    const input=makeInput(f,lane,count)
    const pin=lane==='baseline_universal'?correctedBase:correctedPilot
    const checkpoint=await steps(beforeRepair,input,0,7,'{}',pin)
    const a=await steps(beforeRepair,input,8,8,checkpoint,pin)
    const b=await steps(current,input,8,8,checkpoint,pin)
    assert.deepEqual(JSON.parse(b),JSON.parse(a),'Step 8 checkpoint parity failed: '+lane+' '+count)
    const oldOutput=await steps(beforeRepair,input,9,10,a,pin)
    const newOutput=await steps(current,input,9,10,b,pin)
    assert.deepEqual(newOutput.submitted.universalResult,oldOutput.submitted.universalResult,'Official engine output changed')
    assert.deepEqual(newOutput.submitted.publication,oldOutput.submitted.publication,'Publication changed')
    console.log('PASS STEP8_REPAIR_PARITY',lane,count)
  }
  const comparisons=[]
  for(const [lane,count] of [['baseline_universal',72],['baseline_universal',12],['experimental_mountain_v1',12],['experimental_breakaway_v1',12]]){
    const input=makeInput(f,lane,count)
    const expected=lane==='baseline_universal'?correctedBase:correctedPilot
    const outputs=[]
    for(const [label,worker,pin] of [['original',previous,clock],['candidate',current,expected]]){
      try{
        await steps(worker,input,0,10,'{}',pin)
        outputs.push({label,passed:true})
      }catch(error){
        outputs.push({label,passed:false,error:String(error.message)})
      }
    }
    const [a,b]=outputs
    const sameFailure=!a.passed&&!b.passed&&a.error===b.error
    const record={lane,count,originalPassed:a.passed,candidatePassed:b.passed,sameFailure,originalError:a.error,candidateError:b.error}
    comparisons.push(record)
    console.log('PUBLICATION_COMPARISON',JSON.stringify(record))
  }
  assert.ok(comparisons.every(c=>c.candidatePassed),'Final publication remains blocked; see PUBLICATION_COMPARISON')
}finally{
  delete globalThis.__polTestInput
  rmSync(dir,{recursive:true,force:true})
}
