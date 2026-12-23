import {readFileSync,writeFileSync,unlinkSync} from 'node:fs'
import {resolve,dirname,join} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
const [fixture,worker]=process.argv.slice(2)
const dir=dirname(resolve(worker))
const load=n=>import(pathToFileURL(join(dir,n)).href)
const source=readFileSync(worker,'utf8')
const marker='\nDeno.serve(async (request: Request) => {'
assert.equal(source.split(marker).length,2)
const temp=join(dir,'private-complete-test.ts')
writeFileSync(temp,source.split(marker)[0]+'\nexport {executeStep};\n',{flag:'wx'})
try{
 const {executeStep}=await load('private-positive-test.ts')
 const core=await load('line.ts')
 const {correctedRevision:revision}=await load('candidate-revision.mjs')
 const {prepareVersionIMountainInput}=await load('prepare-version-i-mountain.mjs')
 const c=JSON.parse(readFileSync(fixture,'utf8')).find(c=>c.name.includes('Tropicale')&&Number(c.stage_number)===5)
 assert.ok(c,'Tropicale stage 5 missing')
 const {input}=prepareVersionIMountainInput(structuredClone(c.input),c.climbs)
 const stage=input.stage.stageId,run='offline-run'
 const roles=Object.fromEntries(input.riders.map(r=>[r.riderId,r.terrainSpecialization]))
 const phase9Modifiers=core.buildUniversalPhase9ModifierSummary(input)
 const calculationInput=core.applyUniversalPhase9ModifiersToInput(input,phase9Modifiers)
 const riderReadiness=core.calculateAllRiderReadiness(calculationInput.riders)
 const stageSkillModel=core.calculateStageSkillModel(calculationInput.stage)
 const terrain=core.analyzeTerrain(calculationInput.stage)
 const riderSuitability=core.calculateRiderSuitabilityScores(calculationInput,riderReadiness,stageSkillModel)
 let checkpoint={sourceInput:input,calculationInput,phase9Modifiers,selectedEngineLaneV1:'v1_terrain_i',selectedEngineSourceCommit:revision,terrainPilotRunId:run,stageClassification:core.classifyStage(calculationInput.stage),terrain,difficulty:core.calculateDifficulty(calculationInput,terrain),riderReadiness,stageSkillModel,riderSuitability,roadCommandResolution:core.buildRoadCommandResolution(calculationInput,riderReadiness)}
 let step=1,iterations=0,submitted=null
 while(step<=10){
  assert.ok(++iterations<=500,'Recovery iteration limit exceeded')
  const chunks=[]
  let saved=null
  const lease='offline-lease-'+step
  const client={rpc:async(name,args)=>{
   if(name==='version_i_discover_run_route'||name==='version_i_run_route')return {data:{stage,run,revision,lane:'v1_terrain_i',roles},error:null}
   if(name.includes('heartbeat'))return {data:{status:'ok'},error:null}
   if(name==='universal_race_stage_save_safe_step_v2'){
    assert.equal(args.p_stage_id,stage);assert.equal(args.p_simulation_run_id,run);assert.equal(args.p_lease_token,lease);assert.ok(args.p_next_step===step||args.p_next_step===step+1)
    saved=JSON.parse(args.p_checkpoint_text)
    return {data:{status:'saved'},error:null}
   }
   if(name==='universal_race_stage_write_checkpoint_chunk_v1'){
    assert.equal(args.p_lease_token,lease);assert.equal(args.p_chunk_index,chunks.length);chunks.push(args.p_chunk_text)
    return {data:{status:'saved_chunk'},error:null}
   }
   if(name==='universal_race_stage_finalize_checkpoint_chunks_v1'){
    assert.equal(args.p_lease_token,lease);assert.equal(args.p_chunk_count,chunks.length)
    saved=JSON.parse(chunks.join(''))
    return {data:{status:'saved'},error:null}
   }
   if(name==='universal_race_stage_prepare_checkpoint_shards_v1')return {data:{status:'prepared'},error:null}
   if(name==='universal_race_stage_submit_chunked_calculation_v1'){
    assert.equal(args.p_lease_token,lease);assert.equal(args.p_chunk_count,chunks.length)
    submitted=JSON.parse(chunks.join(''))
    return {data:{status:'submitted'},error:null}
   }
   if(name==='universal_race_stage_complete_safe_mode_v2')return {data:{status:'completed'},error:null}
   throw Error('Unexpected RPC: '+name)
  }}
  const result=await executeStep(client,{stage_id:stage,simulation_run_id:run,lease_token:lease,step,checkpoint_text:JSON.stringify(checkpoint)})
  if(step===10){assert.equal(result.status,'completed');assert.ok(submitted);assert.equal(submitted.verification.primarySourceCommit,revision);assert.equal(submitted.verification.terrainPilotSynchronized,true);console.log('PASS actual worker final submission');break}
  assert.equal(result.status,'step_completed');assert.ok(result.next_step===step||result.next_step===step+1)
  assert.ok(saved);assert.equal(saved.selectedEngineSourceCommit,revision);assert.equal(saved.terrainPilotRunId,run)
  checkpoint=saved
  console.log('PASS actual worker step '+step+' -> '+result.next_step)
  step=result.next_step
 }
 console.log('FINAL: steps 1–10 completed; mocked persistence and submission; encrypted and sharded reads not tested')
}finally{unlinkSync(temp)}
