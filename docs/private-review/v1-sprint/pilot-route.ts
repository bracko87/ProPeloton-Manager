// Trofeo Andratx only. All other stages bypass the pilot RPC.
export const pilotStage = 'd5c73ef5-1124-4a32-ba71-464f9a98b608'
export const pilotRace = '37170a28-709b-44d2-b961-e119e29affc4'
export const pilotLane = 'v1_terrain_i'
export const pilotRevision = '__PILOT_REVISION__'
export type Lookup = (ids: string[] | null) => Promise<any>
export async function pilotEnabled(stageId:string,runId:string,lookup:Lookup) {
  if(stageId!==pilotStage)return false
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
export async function bindRoles(input:any,calculation:any,runId:string,step:number,lookup:Lookup) {
  const ids:string[]=input.riders.map((r:any)=>r.riderId)
  if(!ids.length || new Set(ids).size!==ids.length)throw Error('Invalid pilot starters')
  const response=await lookup(ids)
  if(response.stage!==pilotStage||response.run!==runId||response.lane!==pilotLane||
    response.revision!==pilotRevision||Object.keys(response.roles).length!==ids.length)
    throw Error('Invalid pilot role binding')
  for(const src of [input,calculation]){
    const s=src.stage
    if(src.race.raceId!==pilotRace||s.raceId!==pilotRace||s.stageId!==pilotStage||
       s.stageFormat!=='road_race'||s.terrainType!=='mountain'||s.finishType!=='flat_finish'||
       s.summitFinish!==false)throw Error('Invalid terrain pilot input')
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
