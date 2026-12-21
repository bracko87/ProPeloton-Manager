import {hash} from './stage-pair.mjs'
export const workers={
  runner:'880adb4dc99a66688a09045d6a3ede3b099fd169be41de7ceab3657920178a18',
  'pass1-resume':'13690e172fc2413e3b747624a85d2a4fad9a78f3ec1f0d44f059a7a9e2846499',
  'pass2-resume':'0f4c87839386a2c45ae073fb4915bf92497cfc53bfec34cf6b4b0a360b51c9fa',
  'safe-resume':'2f4e80df3c7497ba1e88ee6f8e17433dfed7cdcca8d95ed81e6c0d38aade1036',
}
export function patchWorker(key,source){
  if(hash(source)!==workers[key])throw Error('Live worker baseline mismatch '+key)
  function edit(a,b){
    if(source.split(a).length!==2)throw Error('Worker anchor '+key+' '+a)
    source=source.replace(a,()=>b)
  }
  const lookup=(stage,run)=>`(ids:string[]|null)=>rpc<any>(supabase,"v1_line_route",{
    p_stage:${stage},p_run:${run},p_revision:pilotRevision,p_ids:ids
  })`
  const active=`const lookupI=${lookup('stageId','runId')};
  const useI=await pilotEnabled(stageId,runId,lookupI);`
  const safe=key==='safe-resume'
  const imports=safe?'pilotLane,checkPilotResume,bindRoles,':''
  const header=`import {${imports}pilotEnabled,pilotRevision} from "./pilot-route.ts";\n`
  if(key==='runner'){
    edit('if (useCheckpointedTestEngine) {',`const pilotStageId=String(claim.stage_id??"");
    const pilotRunId=String(claim.simulation_run_id??"");
    const useI=await pilotEnabled(pilotStageId,pilotRunId,${lookup('pilotStageId','pilotRunId')});
    if (useCheckpointedTestEngine || useI) {`)
    edit('p_reason:"accelerated_clock_checkpointed_calculation"', 'p_reason:useI?"v1_terrain_i":"accelerated_clock_checkpointed_calculation"')
  }else if(!safe){
    const first=key==='pass1-resume'
    const marker=first?'if (safeDecision.safe) {':'if (safeDecision.safe && !useFallback) {'
    edit(marker,active+'\n    if (useI || '+(first?'safeDecision.safe':'(safeDecision.safe && !useFallback)')+') {')
    edit('p_reason: "preemptive_heavy_stage"', 'p_reason: useI?"v1_terrain_i":"preemptive_heavy_stage"')
    const kick='try { await rpc(supabase, "universal_race_stage_kick_safe_worker_v1"); } catch {}'
    const pos=source.indexOf(kick)
    if(pos<0||pos<source.indexOf(active))throw Error('Missing safe worker kick')
    source=source.slice(0,pos)+'if(useI && enabled.status!=="safe_mode_enabled")throw Error("Pilot delegation rejected");\n    '+source.slice(pos)
  }else{
    edit('let input: any;',active+'\n  checkPilotResume(useI,step,runId,checkpoint);\n  let input: any;')
    edit('let engineLaneV1: "baseline_universal"', 'let engineLaneV1: "v1_terrain_i" | "baseline_universal"')
    const phase='phase9Modifiers=selectedCore.buildUniversalPhase9ModifierSummary(input);'
    edit(phase,`if(useI){
      if(engineLaneV1!=="baseline_universal")throw Error("Conflicting pilot lane");
      engineLaneV1=pilotLane;
      selectedCore=terrainCore;
    }
    ${phase}`)
    const calc='calculationInput=selectedCore.applyUniversalPhase9ModifiersToInput(input,phase9Modifiers);'
    edit(calc,calc+'\n    if(useI)await bindRoles(input,calculationInput,runId,step,lookupI);')
    const saved='const savedLane=text(checkpoint.selectedEngineLaneV1);'
    edit(saved,`if(useI){
      await bindRoles(input,calculationInput,runId,step,lookupI);
      engineLaneV1=pilotLane;
      selectedCore=terrainCore;
    }else{
    ${saved}`)
    const close='  if (MANDATORY_OCTOBER_MOUNTAIN_PILOT_IDS.has(stageId) &&'
    edit(close,'  }\n'+close)
    edit('const effectiveSourceCommit = step === 0','const effectiveSourceCommit = useI ? pilotRevision : step === 0')
    edit('selectedEngineLaneV1:engineLaneV1,','selectedEngineLaneV1:engineLaneV1,\n      ...(useI?{terrainPilotRunId:runId}:{}),')
    edit('const usePhysicalPointCrossings=effectiveSourceCommit','const usePhysicalPointCrossings=useI || effectiveSourceCommit')
    edit('if (engineLaneV1 === "experimental_breakaway_v1" &&\n        (!result.', 'if ((useI || engineLaneV1 === "experimental_breakaway_v1") &&\n        (!result.')
    edit('throw new Error("Breakaway V1 replay synchronization failed:', 'throw new Error("Pilot replay synchronization failed:')
    edit('primarySourceCommit:effectiveSourceCommit,','primarySourceCommit:effectiveSourceCommit,\n        ...(useI?{terrainPilotRunId:runId,terrainPilotSynchronized:replaySynchronization.synchronized}:{}),')
    edit('originalSportingPhysicsSourceCommit:PROSPECTIVE_CLOCK_SOURCE_COMMIT','originalSportingPhysicsSourceCommit:useI?pilotRevision:PROSPECTIVE_CLOCK_SOURCE_COMMIT')
  }
  return header+(safe?'import * as terrainCore from "./line.ts";\n':'')+source
}
