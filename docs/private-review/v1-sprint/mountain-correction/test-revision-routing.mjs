import assert from 'node:assert/strict'
import {selectRevision,verifyCheckpoint,originalRevision} from './revision-routing.mjs'
import {discoverWorkerRoute,revisionBoundLookup} from './worker-route-adapter.mjs'
const corrected='private-test-revision',stage='stage',run='run'
const route=(revision,lane=revision===null?'original':'v1_terrain_i')=>({stage,run,revision,lane})
for(const revision of [null,originalRevision,corrected]){
 const calls=[]
 const rpc=async(name,args)=>{calls.push({name,args});return route(revision)}
 const selected=await discoverWorkerRoute(rpc,stage,run,corrected)
 assert.equal(selected.revision,revision)
 assert.equal(selected.corrected,revision===corrected)
 await revisionBoundLookup(rpc,stage,run,selected)(['rider'])
 assert.equal(calls[1].args.p_revision,revision)
 verifyCheckpoint(selected,0,run,{})
 if(revision!==null){
 const checkpoint={selectedEngineLaneV1:'v1_terrain_i',selectedEngineSourceCommit:revision,terrainPilotRunId:run,sourceInput:{},calculationInput:{},phase9Modifiers:{}}
 for(let step=1;step<=10;step++)verifyCheckpoint(selected,step,run,checkpoint)
 assert.throws(()=>verifyCheckpoint(selected,1,run,{...checkpoint,selectedEngineSourceCommit:revision===corrected?originalRevision:corrected}))
 assert.throws(()=>verifyCheckpoint(selected,1,run,{...checkpoint,terrainPilotRunId:'other'}))
 assert.throws(()=>verifyCheckpoint(selected,1,run,{...checkpoint,calculationInput:null}))
 assert.throws(()=>verifyCheckpoint(selected,0,run,checkpoint))
 }else assert.throws(()=>verifyCheckpoint(selected,1,run,{selectedEngineLaneV1:'v1_terrain_i'}))
}
assert.throws(()=>selectRevision(route('unknown'),stage,run,corrected))
assert.throws(()=>selectRevision(route(corrected),'other',run,corrected))
assert.throws(()=>selectRevision(route(corrected),stage,'other',corrected))
for(const revision of [null,originalRevision,corrected]){
 const selected=selectRevision(route(revision),stage,run,corrected)
 for(const pinned of [originalRevision,corrected]){
  assert.throws(()=>verifyCheckpoint(selected,0,run,{selectedEngineSourceCommit:pinned}))
  if(revision===null)for(let step=1;step<=10;step++)assert.throws(()=>verifyCheckpoint(selected,step,run,{selectedEngineSourceCommit:pinned}))
 }
}
console.log('PASS: routing, bound lookup and checkpoint contract (mock RPC only)')
