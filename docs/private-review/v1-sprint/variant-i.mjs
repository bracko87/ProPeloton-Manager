// Private H-to-I experiment. Existing eligibility, tactical orders, group
// boundaries, worker limits and deterministic variation remain in force.
export function variantI(source){
  function edit(anchor,value){
    if(source.split(anchor).length!==2)throw Error('I anchor mismatch '+anchor)
    source=source.replace(anchor,()=>value)
  }
  const marker='function finishSprintComponent('
  edit(marker,`function hillyFinishPercent(stage: UniversalStageInput, rider: UniversalRiderInput): number {
  if(stage.stageFormat === 'road_race' && stage.terrainType === 'hilly' && !stage.summitFinish &&
     (stage.finishType === 'flat_finish' || stage.finishType === 'uphill_finish')){
    if(rider.terrainSpecialization === 'All-rounder') return 15
    if(rider.terrainSpecialization === 'Climber') return 12
  }
  return terrainPercent(stage,rider,'selection')
}

function chaseParticipationI(stage: UniversalStageInput, activity: number, teams: number, explicit: number): number {
  // Mobilize existing workers faster only after the usual chase start.
  return stage.stageFormat === 'road_race' && stage.terrainType === 'flat' &&
    stage.finishType === 'flat_finish' && !stage.summitFinish && teams >= 2 && explicit === 0
    ? Math.sqrt(activity) : activity
}

`+marker)
  const share="  const share = stage.terrainType === 'mountain' ? 0.5 : stage.terrainType === 'hilly' ? 0.25 : 0"
  edit(share,`  if(stage.terrainType === 'hilly' && !stage.summitFinish){
    return rider.sprint * 0.35 + rider.climbing * 0.3 + rider.resistance * 0.2 + rider.endurance * 0.15
  }
`+share)
  edit("finishTerrainPercent: terrainPercent(input.stage, rider, 'selection'),",
       "finishTerrainPercent: hillyFinishPercent(input.stage, rider),")
  const ramp=`    const automaticActivityFactor = clamp(
      (progress - chaseStartFraction) /
        Math.max(0.000001, 1 - chaseStartFraction),
      0,
      1,
    )`
  edit(ramp,ramp.replace('automaticActivityFactor','baseActivityI')+`
    const automaticActivityFactor = chaseParticipationI(
      input.stage, baseActivityI, effectiveAutomaticChasingTeamIds.length, effectiveExplicitChaserCount,
    )`)
  return source
}
