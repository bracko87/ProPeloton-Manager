// Private routing contract; no database or deployment changes.
export const originalRevision='3668d217266411773650bb36b0411d6e082e0520'
export function selectRevision(route,stageId,runId,correctedRevision){
 if(!correctedRevision||correctedRevision===originalRevision)throw Error('Invalid corrected revision')
 if(!runId||route?.stage!==stageId||route?.run!==runId)throw Error('Pilot identity mismatch')
 if(route.lane==='original'&&route.revision===null)return {lane:'original',revision:null,corrected:false,correctedRevision}
 if(route.lane!=='v1_terrain_i'||![originalRevision,correctedRevision].includes(route.revision))throw Error('Pilot source mismatch')
 return {lane:route.lane,revision:route.revision,corrected:route.revision===correctedRevision,correctedRevision}
}
export function verifyCheckpoint(route,step,runId,checkpoint){
 const pinned=checkpoint.selectedEngineLaneV1==='v1_terrain_i'||checkpoint.terrainPilotRunId!=null||checkpoint.selectedEngineSourceCommit===originalRevision||(route.correctedRevision!=null&&checkpoint.selectedEngineSourceCommit===route.correctedRevision)
 if(route.revision===null){if(pinned)throw Error('Unexpected pilot checkpoint');return}
 if(step===0){if(pinned||checkpoint.sourceInput!=null||checkpoint.calculationInput!=null)throw Error('Invalid initial checkpoint');return}
 if(checkpoint.selectedEngineLaneV1!==route.lane||checkpoint.selectedEngineSourceCommit!==route.revision||checkpoint.terrainPilotRunId!==runId||!checkpoint.sourceInput||!checkpoint.calculationInput||!checkpoint.phase9Modifiers)throw Error('Invalid terrain checkpoint')
}
