import {processIncidents} from "./calc.ts"
import {normalize} from "./normalize.ts"
import {bindRoles} from "../_shared/version-i/release-route.ts"
import {verifyCheckpoint, verifyInputIdentity} from "../_shared/version-i/revision-routing.mjs"
import {discoverWorkerRoute, revisionBoundLookup} from "../_shared/version-i/worker-route-adapter.mjs"

const url=Deno.env.get("SUPABASE_URL")!
const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
async function rpc(name:string,args:any) {
  const response=await fetch(url+"/rest/v1/rpc/"+name,{
    method:"POST", headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},
    body:JSON.stringify(args)
  })
  if(!response.ok) throw Error(name+" HTTP "+response.status)
  return response.json()
}
async function recover(ids:any){
  const operation=(p_action:string,p_data:any={})=>rpc("race_recovery_v1",{...ids,p_action,p_data})
  const job=await operation("read")
  if(job.status!=="ready")return job
  const {p_stage_id:stage,p_simulation_run_id:run}=ids
  if (job.step !== 8 && job.step !== 9) throw Error("Unexpected recovery step")
  const route = await discoverWorkerRoute(rpc, stage, run)
  const lookup = revisionBoundLookup(rpc, stage, run, route)
  const readPage=(p_start:number)=>rpc("universal_race_stage_read_checkpoint_shards_v1",{...ids,p_start,p_limit:8})
  const head=job.step===9?await readPage(-1):null
  if (job.step === 9 && (head?.status !== "ready" || !Number.isSafeInteger(head.frames) || head.frames < 1))
    throw Error("Missing replay")
  const cp=head?head.checkpoint:JSON.parse(job.source)
  verifyCheckpoint(route,job.step,run,cp)
  verifyInputIdentity(cp.sourceInput,stage,job.race)
  verifyInputIdentity(cp.calculationInput,stage,job.race)
  if (!cp.phase9Modifiers) throw Error("Missing preserved modifiers")
  if (route.revision !== null)
    await bindRoles(cp.sourceInput,cp.calculationInput,run,job.step,lookup,route.revision)
  else if(cp.selectedEngineLaneV1!=="baseline_universal"||cp.selectedEngineSourceCommit!=="10aa4634882d0c8619a65c03595b960bde1c3996")
    throw Error("Unsupported pinned engine")
  if(job.step===8){
    if((cp.step8Substage??"incidents")!=="incidents")throw Error("Wrong substage")
    const prior=job.cursor?JSON.parse(job.cursor):null
    const limit=Math.max(12,Math.min(72,Math.floor(8000/cp.calculationInput.riders.length)) >> Math.min(2,Math.max(0,job.attempt-2)))
    const result=processIncidents(cp,prior,limit)
    if(result.partial)return operation("progress",{cursor:JSON.stringify(result.partial)})
    const output=JSON.stringify(result.next)
    let count=0
    for(let start=0;start<output.length;){
      let end=Math.min(output.length,start+600000)
      if(end<output.length&&/[\uD800-\uDBFF]/.test(output[end-1]))end--
      const saved=await rpc("universal_race_stage_write_checkpoint_chunk_v1",{
        ...ids,p_chunk_index:count++,p_chunk_text:output.slice(start,end)
      })
      if(saved.status!=="saved_chunk")throw Error("Lost chunk lease")
      start=end
    }
    return operation("incidents",{count})
  }
  const frames:any[]=[]
  for(let i=0;i<head.frames;i+=8){
    const page=await readPage(i)
    if(page.status!=="page"||page.start!==i||!Array.isArray(page.frames)||page.frames.length!==Math.min(8,head.frames-i))throw Error("Incomplete replay page")
    frames.push(...page.frames)
  }
  const changes=normalize(cp,frames)
  return operation("normalized",{frames:frames.length,changes})
}
Deno.serve(async req=>{
  const secret=req.headers.get("x-universal-race-worker-secret")
  if(req.method!=="POST"||!secret||await rpc("verify_universal_race_worker_secret_v1",{p_secret:secret})!==true)
    return new Response("Forbidden",{status:403})
  const b=await req.json()
  if(b.action==="health")return Response.json({status:"ready",version:1})
  const ids={p_stage_id:b.stage,p_simulation_run_id:b.run,p_lease_token:b.token}
  try{
    const result=await recover(ids)
    console.log(JSON.stringify({event:"race_recovery",stage:b.stage,status:result.status}))
    return Response.json({status:result.status})
  }catch(e){
    console.error("Recovery stopped",b.stage,e instanceof Error?e.message.slice(0,160):"unknown")
    return Response.json({status:"retry_after_lease"},{status:500})
  }
})
