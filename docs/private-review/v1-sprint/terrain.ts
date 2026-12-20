// Experimental V1 policy. The role comes from a frozen roster lookup,
// never from a manager's stage plan. Every percentage adjusts a skill
// component before selection. No edits to final ranks or gaps.
type Specialty = 'Sprinter' | 'Climber' | 'All-rounder' | 'Leader' |
  'TT' | 'Breakaway' | 'Domestique'

export function terrainPercent(
  stage: {stageFormat:string, terrainType:string, finishType:string, summitFinish:boolean},
  rider: {terrainSpecialization?: Specialty, climbing:number},
  event: 'selection' | 'sprint',
): number {
  if (stage.stageFormat !== 'road_race') return 0
  const role = rider.terrainSpecialization
  if (event === 'sprint') {
    return stage.terrainType === 'flat' && stage.finishType === 'flat_finish' &&
      !stage.summitFinish && role === 'Sprinter' ? 5 : 0
  }
  if (stage.terrainType === 'hilly') {
    return role === 'Climber' ? 3 : role === 'All-rounder' ? 4 : 0
  }
  if (stage.terrainType !== 'mountain' || !role) return 0
  const skill = rider.climbing
  const skillPct = skill >= 90 ? 6 : skill >= 80 ? 4 : skill >= 75 ? 2 :
    skill >= 70 ? 0 : skill >= 65 ? -3 : skill >= 60 ? -6 : -9
  if (role === 'Climber') return 7 + skillPct
  if (role === 'All-rounder' && skill >= 75) return 3 + skillPct
  // Other specialties cannot gain a mountain bonus through a skill band.
  return (role === 'Sprinter' ? -8 : 0) + Math.min(0,skillPct)
}
