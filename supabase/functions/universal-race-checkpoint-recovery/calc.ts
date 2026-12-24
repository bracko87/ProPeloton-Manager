import * as baseline from './baseline.mjs'
import * as pilot from './pilot.mjs'
export function processIncidents(checkpoint:any,resume:any,limit:number) {
  const selectedCore=checkpoint.selectedEngineLaneV1==="v1_terrain_i"?pilot:baseline
  const input=checkpoint.sourceInput, calculationInput=checkpoint.calculationInput
  const stageId=input.stage.stageId,phase9Modifiers=checkpoint.phase9Modifiers
  let next
      const baseReplayTimelineSource=checkpoint.baseReplayTimeline as any;
    const phase10BaseReplayTimeline=baseReplayTimelineSource;
    if(Array.isArray(phase10BaseReplayTimeline?.checkpoints)){
      for(const row of phase10BaseReplayTimeline.checkpoints){
        row.intermediateResults=[];
        row.teamStates=[];
        // Phase 10 does not need command payloads to calculate incidents.
        // Restore them after the incident pass to avoid duplicating thousands
        // of command objects while the large replay is being transformed.
        row.activeCommands=[];
      }
    }
    console.log(JSON.stringify({event:"step8_phase10",state:"begin",stageId,frames:phase10BaseReplayTimeline?.checkpoints?.length}));
    const phase10Resolution=selectedCore.resolveUniversalPhase10Incidents({resume,limit,
      input:calculationInput,
      sourceInput:input,
      phase9:phase9Modifiers,
      riderReadiness:checkpoint.riderReadiness as any,
      roadCommandResolution:checkpoint.roadCommandResolution as any,
      baseFinishResolution:checkpoint.baseFinishResolution as any,
      baseReplayTimeline:phase10BaseReplayTimeline as any,
    });
    if("partial" in phase10Resolution) return {partial:phase10Resolution.partial}
    console.log(JSON.stringify({event:"step8_phase10",state:"finished",stageId,frames:phase10Resolution?.replayTimeline?.checkpoints?.length}));
      next={...checkpoint,step8Substage:"riders",phase10Incidents:phase10Resolution.summary,
        finishResolution:phase10Resolution.finishResolution,replayTimeline:phase10Resolution.replayTimeline};
      delete next.baseReplayTimeline;
      delete next.baseFinishResolution;
  return {next}
}
