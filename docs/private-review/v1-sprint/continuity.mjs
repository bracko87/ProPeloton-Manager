// Separate Safe Resume diagnostic only. This is never included in A, B or C.
// Do not retroactively detach a rider already ahead, or keep a permanent
// loss when an existing later peloton attack proves the rider returned.
export function withContinuity(source){
  function edit(anchor,value){
    if(source.split(anchor).length!==2)throw Error('Missing continuity anchor')
    source=source.replace(anchor,value)
  }
  const start='  const conflictingPelotonAttackProofKm = ('
  edit(start,`  const checkMountainContinuity =
    input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish'
`+start)
  edit('row.kmFromStart <= corridorEndKm + 0.000001 &&',
    `((checkMountainContinuity && rejoinKm === null) ||
          row.kmFromStart <= corridorEndKm + 0.000001) &&`)
  edit('if (conflictingAttackKm !== null) {',
    `if (conflictingAttackKm !== null ||
          (checkMountainContinuity && isKnownFrontRiderAtProfileKm(row.riderId, contactLossKm))) {`)
  return source
}
