// Alternate interpretation of the same percentages. For mountain climbs
// adjust the full contact score instead of just its climbing component.
// Leave the other decisions and the A/B/C comparison untouched.
export function fullContact(source) {
  function edit(anchor,value){
    if(source.split(anchor).length!==2)throw Error('Missing contact anchor')
    source=source.replace(anchor,value)
  }
  const scale="(1 + terrainPercent(input.stage, rider, 'selection') / 100)"
  edit('climbingAbility * '+scale+' * 0.55 +',
    "(climbingAbility * (input.stage.terrainType === 'mountain' ? 1 : "+scale+") * 0.55 +")
  edit('            lowClimberPressure,',
    "            lowClimberPressure) * (input.stage.terrainType === 'mountain' ? "+scale+" : 1),")
  return source
}

// Second independent sensitivity. Remove the residual finish-only sprint
// instruction on mountain stages. Preserve actual sprint skill and all
// other commands. Use the same non-sprint substitution as summit finishes.
export function noMountainSprintCommand(source) {
  const marker="const allowFinishSprint = flatFinish && phase.phaseNumber === 4"
  if(source.split(marker).length!==2)throw Error('Missing sprint timing anchor')
  return source.replace(marker,marker+" && input.stage.terrainType !== 'mountain'")
}
