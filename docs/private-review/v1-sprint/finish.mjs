// G uses the C selection policy. A flat finish alone does not qualify a
// stage for sprint bonuses. Keep raw skills available for reporting.
export function terrainFinish(source) {
  function edit(anchor,value){
    if(source.split(anchor).length!==2)throw Error('Missing finish anchor '+anchor)
    source=source.replace(anchor,()=>value)
  }
  const marker='export interface UniversalFinishRiderContext {'
  edit(marker,`function finishSprintComponent(stage: UniversalStageInput, rider: UniversalRiderInput): number {
  if (stage.stageFormat !== 'road_race' || stage.finishType !== 'flat_finish') return rider.sprint
  const share = stage.terrainType === 'mountain' ? 0.5 : stage.terrainType === 'hilly' ? 0.25 : 0
  return rider.sprint * (1 - share) + rider.climbing * share
}

`+marker+'\n  readonly finishSprintComponent?: number')
  const allow='            const allowFinishSprint = flatFinish && phase.phaseNumber === 4'
  edit(`            const restrictSprint = sprint && input.stage.stageFormat === 'road_race' &&
              (input.stage.terrainType !== 'flat' || !flatFinish)
`+allow+`
            const resolution = restrictSprint && !allowFinishSprint`,
    `            const sprintInstruction = sprint || requested.resolvedCommand === 'prepare_sprint' ||
              requested.resolvedCommand === 'sprint_train_rider'
            const restrictSprint = sprintInstruction && input.stage.stageFormat === 'road_race' &&
              (input.stage.terrainType !== 'flat' || !flatFinish ||
                input.riders.find(r => r.riderId === riderPlan.riderId)?.terrainSpecialization !== 'Sprinter')
            const resolution = restrictSprint`)
  const flat="terrainPercent(input.stage, rider, 'sprint')"
  const allowBonus="input.stage.stageFormat !== 'road_race' || "+flat+" > 0"
  edit('  if (isFlatSprint) {\n    const roleBonus =',
    '  if (isFlatSprint) {\n    const bonusAllowed = '+allowBonus+'\n    const roleBonus =')
  edit('        rider.sprint * (1 + '+flat,'        finishSprintComponent(input.stage, rider) * (1 + '+flat)
  edit(`          roleBonus +
          commandBonus +
          tacticBonus +
          supportBonus +`,
    `          (bonusAllowed ? roleBonus : 0) +
          (bonusAllowed || command === 'ride_for_stage_result' || command === 'stay_near_front' ? commandBonus : 0) +
          (bonusAllowed || teamPlan !== 'sprint_control' ? tacticBonus : 0) +
          (bonusAllowed ? supportBonus : 0) +`)
  edit('        sprintSkill: rider.sprint,',
    '        finishSprintComponent: finishSprintComponent(input.stage, rider),\n        sprintSkill: rider.sprint,')
  edit('          phase4State?.leadOutSupportReceived ?? 0,',
    '          ('+allowBonus+') ? (phase4State?.leadOutSupportReceived ?? 0) : 0,')
  for(const w of ['0.4, 6)','sprintWeight +']){
    const factor=' * (1 + (context.flatSprintPercent ?? 0) / 100) * '+w
    edit('context.sprintSkill'+factor,'(context.finishSprintComponent ?? context.sprintSkill)'+factor)
  }
  return source
}
