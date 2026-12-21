// H is an isolated experiment on G. Only the skill term changes. The
// underlying sprint/climbing skills remain intact for audits and tie breaks.
export function finishH(source) {
  function replace(anchor,value){
    if(source.split(anchor).length!==2)throw Error('H anchor mismatch '+anchor)
    source=source.replace(anchor,()=>value)
  }
  const field='  readonly flatSprintPercent?: number'
  replace(field,field+'\n  readonly finishTerrainPercent?: number')
  const pct="        flatSprintPercent: terrainPercent(input.stage, rider, 'sprint'),"
  replace(pct,pct+"\n        finishTerrainPercent: terrainPercent(input.stage, rider, 'selection'),")
  const scale='(1 + (context.finishTerrainPercent ?? 0) / 100)'
  const sprint='(context.finishSprintComponent ?? context.sprintSkill) * (1 + (context.flatSprintPercent ?? 0) / 100)'
  replace(sprint+' * 0.4, 6)',sprint+' * 0.4 * '+scale+', 6)')
  const reduced=sprint+' * sprintWeight +\n        context.climbingSkill * climbingWeight'
  replace(reduced,'('+reduced+') * '+scale)
  for(const w of ['0.38','0.42']){
    const climb='context.climbingSkill * '+w+' +'
    replace(climb,'context.climbingSkill * '+w+' * '+scale+' +')
  }
  return source
}
