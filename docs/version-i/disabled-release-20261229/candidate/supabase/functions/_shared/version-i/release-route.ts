import { pilotLane } from './revision-routing.mjs'

const roles = new Set(['Sprinter','Climber','Leader','All-rounder','Breakaway','Domestique','TT'])
export async function bindRoles(input:any, calculation:any, runId:string, step:number,
    lookup:(ids:string[])=>Promise<any>, assignedRevision:string) {
  const ids:string[] = input.riders.map((r:any) => r.riderId)
  if (!ids.length || ids.some(id => typeof id !== 'string' || !id) || new Set(ids).size !== ids.length)
    throw Error('Invalid pilot starters')
  const response = await lookup(ids)
  if (response?.stage !== input.stage.stageId || response.run !== runId || response.lane !== pilotLane ||
      response.revision !== assignedRevision || !response.roles || Object.keys(response.roles).length !== ids.length)
    throw Error('Invalid pilot role binding')
  const teams = new Map(input.riders.map((r:any) => [r.riderId, r.teamId]))
  for (const src of [input, calculation]) {
    const expected = new Set(ids)
    for (const rider of src.riders) {
      const role = response.roles[rider.riderId]
      if (!expected.delete(rider.riderId) || !roles.has(role) || teams.get(rider.riderId) !== rider.teamId)
        throw Error('Invalid pilot roster or role')
      if (step === 0) rider.terrainSpecialization = role
      else if (rider.terrainSpecialization !== role) throw Error('Pilot role changed')
    }
    if (expected.size) throw Error('Pilot roster incomplete')
  }
}
