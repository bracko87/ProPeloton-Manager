import {readFileSync} from 'node:fs'
const policy=readFileSync(new URL('./terrain.ts',import.meta.url),'utf8').replace(/\r\n/g,'\n')

// Input must be the sprint-corrected B source. All four pinned variants
// must match each insertion point exactly once.
export function balance(source) {
  function edit(anchor,value) {
    if(source.split(anchor).length!==2) throw Error('V1 anchor mismatch '+anchor)
    source=source.replace(anchor,()=>value)
  }
  const rider='export interface UniversalRiderInput {'
  edit(rider,policy+'\n'+rider+'\n  readonly terrainSpecialization?: Specialty')
  const context='export interface UniversalFinishRiderContext {'
  edit(context,context+'\n  readonly flatSprintPercent?: number')
  const selection="(1 + terrainPercent(input.stage, rider, 'selection') / 100)"
  for(const [name,weight] of [['terrainAbilityScore',''],['terrainAbility','0.58'],['climbingAbility','0.55']]){
    edit(name+' * '+weight,name+' * '+selection+' * '+weight)
  }
  const flat="terrainPercent(input.stage, rider, 'sprint')"
  edit('        rider.sprint * 0.46 +','        rider.sprint * (1 + '+flat+' / 100) * 0.46 +')
  edit('        sprintSkill: rider.sprint,','        flatSprintPercent: '+flat+',\n        sprintSkill: rider.sprint,')
  for(const weight of ['0.4, 6)','sprintWeight +']){
    edit('context.sprintSkill * '+weight,'context.sprintSkill * (1 + (context.flatSprintPercent ?? 0) / 100) * '+weight)
  }
  return source
}
