import { selectRevision } from './revision-routing.mjs'

export async function discoverWorkerRoute(rpc, stage, run) {
  const route = await rpc('version_i_discover_run_route', { p_stage: stage, p_run: run })
  return selectRevision(route, stage, run)
}

export function revisionBoundLookup(rpc, stage, run, route) {
  return ids => rpc('version_i_run_route', {
    p_stage: stage, p_run: run, p_revision: route.revision, p_ids: ids,
  })
}
