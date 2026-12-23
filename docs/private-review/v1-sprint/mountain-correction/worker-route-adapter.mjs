// Private worker integration helper. The corrected revision is supplied by the release manifest.
import {selectRevision} from './revision-routing.mjs'
export async function discoverWorkerRoute(rpc,stageId,runId,correctedRevision){
 const response=await rpc('version_i_discover_run_route',{p_stage:stageId,p_run:runId})
 return selectRevision(response,stageId,runId,correctedRevision)
}
export function revisionBoundLookup(rpc,stageId,runId,route){
 return ids=>rpc('version_i_run_route',{p_stage:stageId,p_run:runId,p_revision:route.revision,p_ids:ids})
}
