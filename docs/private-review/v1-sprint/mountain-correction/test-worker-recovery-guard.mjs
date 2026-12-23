import {readFileSync,writeFileSync,unlinkSync} from 'node:fs'
import {resolve,dirname,join} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
const [worker]=process.argv.slice(2)
const source=readFileSync(worker,'utf8')
const marker='\nDeno.serve(async (request: Request) => {'
assert.equal(source.split(marker).length,2)
const temp=join(dirname(resolve(worker)),'private-guard-test.ts')
writeFileSync(temp,source.split(marker)[0]+'\nexport {executeStep};\n',{flag:'wx'})
try{
 const {executeStep}=await import(pathToFileURL(temp).href)
 const {correctedRevision}=await import(pathToFileURL(join(dirname(temp),'candidate-revision.mjs')).href)
 const stage='offline-stage',run='offline-run'
 for(const revision of [null,correctedRevision]){
  for(const step of [0,1,5,10]){
   const calls=[]
   const client={rpc:async(name,args)=>{
    calls.push(name)
    if(name==='version_i_discover_run_route')return {data:{stage,run,revision,lane:revision===null?'original':'v1_terrain_i'},error:null}
    if(name.includes('heartbeat'))return {data:{status:'ok'},error:null}
    throw Error('Unexpected RPC: '+name)
   }}
   const checkpoint={selectedEngineSourceCommit:correctedRevision}
   await assert.rejects(()=>executeStep(client,{stage_id:stage,simulation_run_id:run,lease_token:'offline-lease',step,checkpoint_text:JSON.stringify(checkpoint)}),/Unexpected pilot checkpoint|Invalid initial checkpoint|Invalid terrain checkpoint/)
   assert.ok(calls.includes('version_i_discover_run_route'))
   assert.ok(calls.every(n=>n.includes('heartbeat')||n==='version_i_discover_run_route'))
   console.log('PASS '+(revision===null?'legacy':'corrected')+' step '+step)
  }
 }
 console.log('FINAL: 8/8 actual worker rejection cases; mocked RPC, no production access')
}finally{unlinkSync(temp)}
