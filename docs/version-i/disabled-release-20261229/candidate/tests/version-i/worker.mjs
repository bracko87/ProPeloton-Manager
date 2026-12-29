import {writeFileSync} from 'node:fs'
import {isDeepStrictEqual} from 'node:util'
import assert from 'node:assert/strict'
import {worker} from './offline.mjs'
import {originalRevision} from '../../supabase/functions/_shared/version-i/revision-routing.mjs'
import {correctedRevision} from '../../supabase/functions/_shared/version-i/candidate-revision.mjs'
const execute=await worker('safe-resume','executeStep')
const recover=await worker('checkpoint-recovery','recover')
const base='10aa4634882d0c8619a65c03595b960bde1c3996'
const id=n=>'90000000-0000-4000-8000-'+String(n).padStart(12,'0')
const stage=id(1),race=id(2),run=id(3)
const riders=Array.from({length:Number(process.env.RIDERS||12)},(_,i)=>({
  rider_id:id(100+i),team_id:id(500+Math.floor(i/6)),rider_name:'Rider '+i,
  role_code:i%6?'Domestique':'Leader',climbing:65+i%15,sprint:61+i%23,flat:70,endurance:76,
  recovery:65,resistance:65,race_iq:62,time_trial:66,teamwork:70,overall:70,morale:80,
  start_number:i+1,availability_status:'fit',fatigue_before_stage:i%15,
}))
const roles=Object.fromEntries(riders.map(r=>[r.rider_id,r.role_code]))
const payload={
 race:{id:race,is_stage_race:true,stage_count:7,start_date:'2000-01-24'},
 stage:{id:stage,race_id:race,stage_number:5,terrain_type:'mountain',distance_km:138,flat_pct:20,hilly_pct:40,mountain_pct:40,cobbled_pct:0,
   mountain_climbs_json:[{km:58,length_km:9.6,avg_gradient:5.9},{km:138,length_km:11.8,avg_gradient:6.4}]},
 profile:{profile_type:'mountain',elevation_gain_m:1900,
   profile_points:[[0,20],[48.4,50],[58,331],[95,80],[126.2,110],[138,490]].map(([km,elevation_m])=>({km,elevation_m}))},
 participant_teams:[...new Set(riders.map(r=>r.team_id))].map(team_id=>({team_id,race_id:race,status:'accepted',team_name:team_id})),
 participant_riders:riders.map(({rider_id,team_id,start_number})=>({rider_id,team_id,start_number,race_id:race})),
 rider_inputs:riders,stage_points:[
  ['START',0,[],[]],['KOM',58,[10,6,4,2,1],[]],['INTERMEDIATE_SPRINT',64,[12,8,5,3,1],[3,2,1]],
  ['KOM',138,[15,10,6,4,2,1],[6,4,2]],['FINISH',138,[15,12,9,7,6,5,4,3,2,1],[10,6,4]]
 ].map(([point_type,km_from_start,points_scheme,time_bonus_seconds],i)=>({id:id(901+i),point_type,km_from_start,points_scheme,time_bonus_seconds,kom_category:i===1?'2':'1'})),
}
const query={select(){return this},eq(){return this},async maybeSingle(){return {data:null,error:null}}}
const common={stage_id:stage,simulation_run_id:run,race_id:race,lease_token:id(4)}
const clone=x=>JSON.parse(JSON.stringify(x))
// Exercise the key reordering encountered in JSONB replay shards.
const shard=x=>JSON.parse(JSON.stringify(x),(_,v)=>{
 if(!v || typeof v!=='object' || Array.isArray(v))return v
 return Object.fromEntries(Object.keys(v).sort((a,b)=>a.length-b.length||(a<b?-1:a>b?1:0)).map(k=>[k,v[k]]))
})
const route=revision=>({stage,run,revision,lane:revision?'v1_terrain_i':'original',roles})
async function runSteps(revision,interrupt=false,negative=false){
 let cp={},step=0,loads=0,submitted,completed=0,iteration=0,progress=0,normalized=0
 const rpc=async(name,a)=>{
  if(name.includes('heartbeat'))return {}
  if(name==='version_i_discover_run_route'){assert.deepEqual(a,{p_stage:stage,p_run:run});return route(revision)}
  if(name==='version_i_run_route'){assert.equal(a.p_revision,revision);assert.equal(a.p_ids.length,riders.length);return route(revision)}
  if(name==='universal_race_stage_get_calculation_payload_v1'){loads++;return clone(payload)}
  if(name==='get_race_stage_pre_stage_standings_v1')return []
  if(name==='universal_race_stage_prepare_checkpoint_shards_v1')return {status:'prepared'}
  assert.equal(a.p_stage_id,stage);assert.equal(a.p_simulation_run_id,run);assert.equal(a.p_lease_token,common.lease_token)
  if(name.endsWith('read_checkpoint_shards_v1')){
    const frames=cp.replayTimeline.checkpoints
    if(a.p_start===-1)return {status:'ready',frames:frames.length,checkpoint:shard({...cp,replayTimeline:{...cp.replayTimeline,checkpoints:[]}})}
    return {start:a.p_start,status:'page',frames:shard(frames.slice(a.p_start,a.p_start+a.p_limit))}
  }
  if(name.endsWith('write_checkpoint_chunk_v1')){assert.equal(a.p_chunk_index,chunks.length);chunks.push(a.p_chunk_text);return {status:'saved_chunk'}}
  if(name.endsWith('save_safe_step_v2')||name.endsWith('finalize_checkpoint_chunks_v1')){
    if(step===7){
     assert.equal(chunks.length>0,revision===correctedRevision)
     assert.equal(a.p_phase,'safe_mode_step_7_complete')
     assert.equal(a.p_next_step,8)
    }
    if(chunks.length)assert.equal(a.p_chunk_count,chunks.length)
    saved=JSON.parse(a.p_checkpoint_text??chunks.join(''));return {status:'saved'}
  }
  if(name.endsWith('submit_chunked_calculation_v1')){
    assert.equal(a.p_chunk_count,chunks.length)
    submitted=JSON.parse(chunks.join(''))
    if(process.env.VERSION_I_DB_FIXTURE && revision===correctedRevision && !interrupt && !negative) writeFileSync(process.env.VERSION_I_DB_FIXTURE,JSON.stringify({input:a.p_input_snapshot,output:submitted}))
    return {status:negative?'stale_lease':'calculated_hidden',stage_id:stage,simulation_run_id:run,race_id:race,phase11_manifest_ready:true}
  }
  if(name.endsWith('complete_safe_mode_v2')){completed++;return {status:'completed'}}
  if(name==='race_recovery_v1'){
    if(a.p_action==='read')return {status:'ready',race,step,attempt:2,source:step===8?JSON.stringify(cp):null,cursor}
    if(a.p_action==='progress'){progress++;cursor=a.p_data.cursor;return {status:'saved'}}
    if(a.p_action==='incidents'){assert.equal(a.p_data.count,chunks.length);cp=JSON.parse(chunks.join(''));return {status:'saved'}}
    if(a.p_action==='normalized'){
      normalized++;const frames=cp.replayTimeline.checkpoints
      assert.equal(a.p_data.frames,frames.length)
      for(const [k,v] of Object.entries(a.p_data.changes))frames[k]=v
      step=10;return {status:'saved'}
    }
  }
  throw Error('Unexpected RPC '+name)
 }
 const client={from:()=>query,rpc:async(n,a)=>({data:await rpc(n,a),error:null})}
 let chunks,saved,cursor=null
 for(;;){
   assert.ok(++iteration<500)
   chunks=[];saved=null
   if(interrupt && ((step===8&&!cp.step8Substage)||step===9)){
     const res=await recover({p_stage_id:stage,p_simulation_run_id:run,p_lease_token:common.lease_token},rpc)
     assert.equal(res.status,'saved');continue
   }
   const call=()=>execute(client,{...common,step,checkpoint_sharded:step>=9,checkpoint_text:step>=9?null:JSON.stringify(cp)})
   if(step===10&&negative){await assert.rejects(call,/Pilot submission/);assert.equal(completed,0);return}
   const result=await call()
   if(step===10){assert.equal(result.status,'completed');break}
   assert.equal(result.status,'step_completed')
   assert.ok([step,step+1].includes(result.next_step))
   assert.equal(saved.selectedEngineSourceCommit,revision??base)
   if(revision)assert.equal(saved.terrainPilotRunId,run)
   if(step===0){
    assert.equal(saved.sourceInput.stage.profilePoints.at(-1).elevationM>1000,revision===correctedRevision)
    if(revision)assert.equal(saved.sourceInput.riders[0].terrainSpecialization,'Leader')
   }
   cp=saved;step=result.next_step
 }
 assert.equal(loads,1);assert.equal(completed,1)
 if(interrupt){assert.ok(progress>0);assert.equal(normalized,1)}
 assert.equal(submitted.verification.primarySourceCommit,revision??base)
 if(revision)assert.equal(submitted.verification.terrainPilotSynchronized,true)
 assert.equal(submitted.applicationManifest.riderStateRows.length,riders.length)
 assert.equal(submitted.applicationManifest.readyForApplication,true)
 assert.equal(submitted.publication.pointResults.length,26)
 console.log('PASS',revision??'legacy',riders.length,'riders',iteration,'iterations',progress,'incident saves',normalized,'normalizations')
 return submitted
}
for(const rev of [correctedRevision,originalRevision,null]){
 const direct=await runSteps(rev)
 const resumed=await runSteps(rev,true)
 assert.ok(isDeepStrictEqual(resumed,direct),'Recovered result differs from original for '+rev)
 console.log('PASS restored output equals uninterrupted output',rev)
}
await runSteps(correctedRevision,false,true)
console.log('PASS rejected submission cannot complete')
