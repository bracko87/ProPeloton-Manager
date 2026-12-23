// Universal stage reservation; database is the authority.
export const pilotLane = 'v1_terrain_i'
export const pilotRevision = '3668d217266411773650bb36b0411d6e082e0520'
export type Lookup = (ids: string[] | null) => Promise<any>
export async function pilotEnabled(stageId:string,runId:string,lookup:Lookup) {
  const p=await lookup(null)
  if(!runId || p?.stage!==stageId || p?.run!==runId) throw Error('Pilot identity mismatch')
  if(p.lane==='original' && p.revision===null)return false
  if(p.lane!==pilotLane || p.revision!==pilotRevision)throw Error('Pilot source mismatch')
  return true
}
export function checkPilotResume(active:boolean,step:number,runId:string,checkpoint:any) {
  const pinned=checkpoint.selectedEngineLaneV1===pilotLane ||
    checkpoint.selectedEngineSourceCommit===pilotRevision || checkpoint.terrainPilotRunId!=null
  if(!active && pinned)throw Error('Unexpected pilot checkpoint')
  if(active && (step===0 ? pinned || checkpoint.sourceInput!=null || checkpoint.calculationInput!=null :
    checkpoint.selectedEngineLaneV1!==pilotLane || checkpoint.selectedEngineSourceCommit!==pilotRevision ||
    checkpoint.terrainPilotRunId!==runId))throw Error('Invalid terrain checkpoint')
}
export async function bindRoles(input:any,calculation:any,runId:string,step:number,lookup:Lookup,assignedRevision:string=pilotRevision) {
  const ids:string[]=input.riders.map((r:any)=>r.riderId)
  if(!ids.length || new Set(ids).size!==ids.length)throw Error('Invalid pilot starters')
  const response=await lookup(ids)
  if(response.stage!==input.stage.stageId||response.run!==runId||response.lane!==pilotLane||
    response.revision!==assignedRevision||Object.keys(response.roles).length!==ids.length)
    throw Error('Invalid pilot role binding')
  for(const src of [input,calculation]){
    const s=src.stage
    if(src.race.raceId!==input.race.raceId||s.raceId!==input.race.raceId||s.stageId!==input.stage.stageId)throw Error('Invalid terrain pilot input')
    const expected=new Set(ids)
    for(const rider of src.riders){
      const role=response.roles[rider.riderId]
      if(!expected.delete(rider.riderId)||!['Sprinter','Climber','Leader','All-rounder','Breakaway','Domestique','TT'].includes(role))
        throw Error('Pilot role missing')
      if(step===0)rider.terrainSpecialization=role
      else if(rider.terrainSpecialization!==role)throw Error('Pilot role changed')
    }
    if(expected.size)throw Error('Pilot roster incomplete')
  }
}
