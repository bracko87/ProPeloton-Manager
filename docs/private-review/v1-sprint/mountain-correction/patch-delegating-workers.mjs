// Private source transformer; fails closed if deployed source differs.
export function patchDelegatingWorker(source,kind){
 const old='import {pilotEnabled,pilotRevision} from "./release-route.ts";'
 if(source.split(old).length!==2)throw Error('Unexpected routing import')
 let next=source.replace(old,'import {discoverWorkerRoute} from "./worker-route-adapter.mjs";\nimport {correctedRevision} from "./candidate-revision.mjs";')
 const pattern=kind==='runner'
 ? /const useI=await pilotEnabled\(pilotStageId,pilotRunId,\(ids:string\[\]\|null\)=>rpc<any>\(supabase,"version_i_run_route",\{\s*p_stage:pilotStageId,p_run:pilotRunId,p_revision:pilotRevision,p_ids:ids\s*\}\)\);/
 : /const lookupI=\(ids:string\[\]\|null\)=>rpc<any>\(supabase,"version_i_run_route",\{\s*p_stage:stageId,p_run:runId,p_revision:pilotRevision,p_ids:ids\s*\}\);\s*const useI=await pilotEnabled\(stageId,runId,lookupI\);/
 if(!pattern.test(next))throw Error('Unexpected routing block')
 const ids=kind==='runner'?'pilotStageId,pilotRunId':'stageId,runId'
 next=next.replace(pattern,'const routeI=await discoverWorkerRoute((name:string,args:any)=>rpc<any>(supabase,name,args),'+ids+',correctedRevision);\n  const useI=routeI.revision!==null;')
 if(/\bpilotRevision\b|\bpilotEnabled\b/.test(next))throw Error('Old routing reference remains')
 return next
}
