import assert from 'node:assert/strict'
import {pilotEnabled,pilotRevision,pilotLane,checkPilotResume,bindRoles} from './release-route.ts'
const stage='stage-a',run='run-a'
const original=async()=>({stage,run,lane:'original',revision:null})
const selected=async()=>({stage,run,lane:pilotLane,revision:pilotRevision,roles:{r1:'Climber',r2:'TT'}})
assert.equal(await pilotEnabled(stage,run,original),false)
assert.equal(await pilotEnabled(stage,run,selected),true)
await assert.rejects(()=>pilotEnabled(stage,run,async()=>({...await selected(),run:'wrong'})))
await assert.rejects(()=>pilotEnabled(stage,run,async()=>({...await selected(),revision:'wrong'})))
checkPilotResume(true,0,run,{})
const checkpoint={selectedEngineLaneV1:pilotLane,selectedEngineSourceCommit:pilotRevision,terrainPilotRunId:run}
checkPilotResume(true,1,run,checkpoint)
assert.throws(()=>checkPilotResume(false,1,run,checkpoint))
assert.throws(()=>checkPilotResume(true,1,'other',checkpoint))
assert.throws(()=>checkPilotResume(true,0,run,checkpoint))
for(const format of ['road_race','individual_time_trial','team_time_trial','prologue']){
  const input={race:{raceId:'race-a'},stage:{stageId:stage,raceId:'race-a',stageFormat:format},riders:[{riderId:'r1'},{riderId:'r2'}]}
  const calculation=structuredClone(input)
  await bindRoles(input,calculation,run,0,selected)
  assert.equal(input.riders[0].terrainSpecialization,'Climber')
  assert.equal(calculation.riders[1].terrainSpecialization,'TT')
  await bindRoles(input,calculation,run,1,selected)
  calculation.riders[0].terrainSpecialization='Sprinter'
  await assert.rejects(()=>bindRoles(input,calculation,run,1,selected))
  console.log('PASS route and frozen roles',format)
}
console.log('PASS offline route identity, revision and checkpoint checks; no database or engine execution')
