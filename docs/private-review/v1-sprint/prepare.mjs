import {execFileSync} from 'node:child_process'
import {writeFileSync,mkdirSync} from 'node:fs'
import {join} from 'node:path'
import {pathToFileURL} from 'node:url'
const direct='f86091cd650f33c1cacb8e62eb8953bafd4f9f27'
export const pins={
 direct:[direct,'DirectWorker','87f26378e5083148a13a8af0caa012b827a40351'],
 Runner:[direct,'RunnerFallback','1d3332b58b8ed6999bedda97d1ddcb9fa1b76589'],
 Pass2:[direct,'Pass2Fallback','66d883bc7422b3f336cc8ef507b07bd36206127b'],
 safe:['10aa4634882d0c8619a65c03595b960bde1c3996','ReplayCpuOptimized','62f7b3fe30016f2d3d7c8f298fc9565d23876ce4'],
}
export function correct(source){
 function edit(before,after){
   if(source.split(before).length!==2)throw Error('Unexpected V1 source: '+before)
   source=source.replace(before,after)
 }
 const effect='export interface UniversalRoadCommandEffect {'
 edit(effect,effect+'\n  readonly preSprintEffort?: number')
 edit('            const resolution = resolveRoadCommandForPhase(', '            const requested = resolveRoadCommandForPhase(')
 const marker='            const behaviour = getRoadCommandBehaviour(\n              resolution.resolvedCommand,'
 edit(marker,`            // V1 sprint timing. Keep saved instructions intact for audit.
            const sprint = requested.resolvedCommand === 'sprint' ||
              requested.resolvedCommand === 'final_sprint'
            const flatFinish = input.stage.finishType === 'flat_finish' &&
              !input.stage.summitFinish
            const restrictSprint = sprint && input.stage.stageFormat === 'road_race' &&
              (input.stage.terrainType !== 'flat' || !flatFinish)
            const allowFinishSprint = flatFinish && phase.phaseNumber === 4
            const resolution = restrictSprint && !allowFinishSprint
              ? { ...requested, resolvedCommand: 'stay_near_front' as const }
              : requested
            const effect = calculateRoadCommandEffect(
              resolution.resolvedCommand, riderPlan.stageRole, phase.phaseNumber,
            )
            // A sprint costs normal front positioning before the final km.
            // Neither a saved nor a role-default sprint helps hold a climb.
            const commandEffect = restrictSprint ? {
              ...effect,
              performanceModifier: 0,
              preSprintEffort: calculateRoadCommandEffect(
                'stay_near_front', riderPlan.stageRole, phase.phaseNumber,
              ).roleAdjustedEffortMultiplier,
            } : effect
`+marker)
 edit(`              commandEffect: calculateRoadCommandEffect(
                resolution.resolvedCommand,
                riderPlan.stageRole,
                phase.phaseNumber,
              ),`,'              commandEffect,')
 const timing="  if (\n    phaseResolution.commandEffect.effectTiming === 'objective_only'"
 edit(timing,`  if (phaseResolution.commandEffect.preSprintEffort !== undefined) {
    return phaseResolution.commandEffect.preSprintEffort
  }
`+timing)
 const lastKm='                1,\n                Math.max(phaseBoundary.startKm, input.stage.distanceKm - 1),'
 edit(lastKm,lastKm.replace('1,','phase.commandEffect.preSprintEffort ?? 1,'))
 return source
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href){
 const root=process.argv[2]
 if(!root)throw Error('Supply an unused output directory')
 mkdirSync(root)
 for(const [key,[sha,name,blob]] of Object.entries(pins)){
   const out=join(root,key)
   mkdirSync(out)
   const spec=sha+':src/universal-race-engine/runRaceEngine'+name+'PointCrossingV1.ts'
   const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:4000000})
   if(git('rev-parse',spec).trim()!==blob)throw Error('Source mismatch '+key)
   const source=git('show',spec)
   writeFileSync(join(out,key+'.ts'),correct(source))
   writeFileSync(join(out,'original-'+key+'.ts'),source)
   if(source.includes("from './pointCrossingOrderV1.ts'"))
     writeFileSync(join(out,'pointCrossingOrderV1.ts'),git('show',sha+':src/universal-race-engine/pointCrossingOrderV1.ts'))
 }
}
