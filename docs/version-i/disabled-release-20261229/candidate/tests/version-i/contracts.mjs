import {test} from 'node:test'
import assert from 'node:assert/strict'
import {worker} from './offline.mjs'
import {selectRevision,verifyCheckpoint,originalRevision as old} from '../../supabase/functions/_shared/version-i/revision-routing.mjs'
import {correctedRevision as pin} from '../../supabase/functions/_shared/version-i/candidate-revision.mjs'
import {prepareVersionIMountainInput as prepare} from '../../supabase/functions/universal-race-stage-safe-resume/prepare-version-i-mountain.mjs'
const stage='stage',run='run',race='race'
const input={stage:{stageId:stage,raceId:race,terrainType:'mountain',stageFormat:'road_race',distanceKm:20,
 profilePoints:[{km:0,elevationM:100},{km:20,elevationM:200}],elevationGainM:900,summitFinish:false,finishType:'flat_finish'},
 race:{raceId:race},riders:[{riderId:'a',teamId:'t',terrainSpecialization:'Leader'}]}
const climb={km:20,length_km:10,avg_gradient:6}
const route=revision=>({stage,run,lane:revision?'v1_terrain_i':'original',revision,roles:{a:'Leader'}})
const cp={sourceInput:input,calculationInput:input,phase9Modifiers:{},terrainPilotRunId:run,selectedEngineLaneV1:'v1_terrain_i',selectedEngineSourceCommit:pin}
test('mountain correction interpolates to the registered gradient without mutating input',()=>{
 const next=prepare(input,[climb]).input.stage
 assert.equal(next.profilePoints.at(-1).elevationM,750)
 assert.equal(next.summitFinish,true)
 assert.equal(next.finishType,'summit_finish')
 assert.equal(input.stage.profilePoints.length,2)
 assert.equal(input.stage.summitFinish,false)
})
test('budget rejection keeps all original finish fields',()=>{
 const data={...input,stage:{...input.stage,elevationGainM:200}}
 const result=prepare(data,[climb])
 assert.equal(result.input,data)
 assert.ok(result.audit.rejectedChanges.length)
})
test('invalid optional climb metadata never causes partial corrections',()=>{
 for(const bad of [[],[null],[climb,climb],[{...climb,km:21}],[{...climb,avg_gradient:'bad'}],[{...climb,length_km:-2}]]){
  const r=prepare(input,bad);assert.equal(r.input,input);assert.ok(r.audit.warnings.length)
 }
})
test('flat, hilly, cobbled and time trials are unchanged',()=>{
 for(const stage of [{terrainType:'flat'},{terrainType:'hilly'},{terrainType:'cobbled'},{stageFormat:'team_time_trial'},{stageFormat:'individual_time_trial'}]){
  const other={...input,stage:{...input.stage,...stage}}
  assert.equal(prepare(other,[climb]).input,other)
 }
})
test('cannot mix reservations, checkpoints or revisions',()=>{
 for(const revision of [pin,old,null]){
  const r=selectRevision(route(revision),stage,run)
  assert.throws(()=>selectRevision(route(revision),stage,'other'))
  assert.throws(()=>selectRevision(route(revision),'other',run))
  for(let i=1;i<=10;i++){
   for(const other of [pin,old,null].filter(x=>x!==revision))
    assert.throws(()=>verifyCheckpoint(r,i,run,{...cp,selectedEngineSourceCommit:other}))
  }
 }
 assert.throws(()=>selectRevision(route('f'.repeat(40)),stage,run))
 assert.throws(()=>verifyCheckpoint(route(pin),0,run,{selectedEngineLaneV1:'baseline_universal'}))
})
const execute=await worker('safe-resume','executeStep')
const claim={stage_id:stage,simulation_run_id:run,race_id:race,lease_token:'token',step:1}
test('worker rejects malformed claim, cross-race resume, changed specialties and missing pins before persistence',async()=>{
 const client={rpc:async n=>{
  if(n.includes('heartbeat'))return {data:{}}
  if(n.startsWith('version_i_'))return {data:route(pin)}
  throw Error('Unexpected '+n)
 }}
 for(const [delta,err] of [[{step:-1},/Invalid safe-mode/],[{step:1.5},/Invalid safe-mode/],[{race_id:'other'},/identity mismatch/],[{lease_token:''},/missing identity/]])
   await assert.rejects(execute(client,{...claim,checkpoint_text:JSON.stringify(cp),...delta}),err)
 for(const [delta,err] of [[{terrainPilotRunId:null},/terrain checkpoint/],[{phase9Modifiers:null},/terrain checkpoint/],[{selectedEngineSourceCommit:old},/terrain checkpoint/],[{sourceInput:{...input,riders:[{...input.riders[0],terrainSpecialization:'TT'}]}},/role changed/]])
   await assert.rejects(execute(client,{...claim,checkpoint_text:JSON.stringify({...cp,...delta})}),err)
})
test('shard read rejects stale leases, repeated offsets and incomplete pages',async()=>{
 for(const page of [{status:'stale_lease'},{status:'page',start:8,frames:[{}]},{status:'page',start:0,frames:[]}]){
  await assert.rejects(execute({rpc:async(n,a)=>({data:a.p_start===-1?{status:'ready',frames:1,checkpoint:cp}:page})},
    {...claim,step:9,checkpoint_sharded:true}),/Replay page/)
 }
})
const retry=await worker('checkpoint-recovery','recover')
test('retry refuses wrong run or revision, exits on stale lease',async()=>{
 const ids={p_stage_id:stage,p_simulation_run_id:run,p_lease_token:'token'}
 assert.deepEqual(await retry(ids,async()=>({status:'stale'})),{status:'stale'})
 for(const r of [route(old),{...route(pin),run:'other'},route('x')])
  await assert.rejects(retry(ids,async n=>n==='race_recovery_v1'?{status:'ready',step:8,race,source:JSON.stringify(cp)}:r),/mismatch|Invalid terrain checkpoint/)
})
for(const [kind,fn] of [['runner','runLifecycleTick'],['pass1-resume','executePass1'],['pass2-resume','executeOne']]){
 const perform=await worker(kind,fn)
 test(kind+' delegates both pinned revisions even on a normal clock',async()=>{
  for(const revision of [old,pin]){
   const actions=[]
   const client={from:()=>({select(){return this},eq(){return this},maybeSingle:async()=>({data:{speed_multiplier:2}})}),
    async rpc(n,a){
     if(n.includes('claim_'))return {data:actions.length?{status:'idle'}:{...claim,status:'claimed'}}
     if(n.includes('heartbeat')||n.includes('lifecycle')||n.includes('reopen')||n.includes('kick')||n.includes('get_calculation_payload'))return {data:{}}
     if(n==='version_i_discover_run_route')return {data:route(revision)}
     if(n.endsWith('enable_safe_mode_v1')){actions.push(a);return {data:{status:'safe_mode_enabled'}}}
     throw Error(n)
    }}
   const res=await perform(client,claim)
   assert.equal(actions.length,1)
   assert.equal(actions[0].p_reason,'v1_terrain_i')
   assert.equal(actions[0].p_simulation_run_id,run)
   assert.equal(res.status,kind==='runner'?'completed':'safe_mode_queued')
  }
 })
}
test('recovery rejects a bogus shard offset before the first write',async()=>{
 const ids={p_stage_id:stage,p_simulation_run_id:run,p_lease_token:'token'}
 await assert.rejects(retry(ids,async(n,a)=>{
  if(n==='race_recovery_v1')return {status:'ready',step:9,race}
  if(n.startsWith('version_i_'))return route(pin)
  if(a.p_start===-1)return {status:'ready',frames:1,checkpoint:cp}
  if(a.p_start===0)return {status:'page',start:8,frames:[{}]}
  throw Error('Unexpected write')
 }),/Incomplete replay page/)
})
