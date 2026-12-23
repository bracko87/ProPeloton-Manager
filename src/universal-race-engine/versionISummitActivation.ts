// Apply only to a newly claimed Version I input, before checkpoint persistence.
// Never call on legacy inputs or resumed checkpoints.
export function activateVersionISummitSelectivity<T extends {stage: {stageFormat: string; terrainType: string; summitFinish: boolean; summitFinishSelectivityV1?: boolean}}>(input: T, lane: string): T {
  if (lane !== 'v1_terrain_i') return input
  const stage = input.stage
  return {...input, stage: {...stage, summitFinishSelectivityV1:
    stage.stageFormat === 'road_race' &&
    stage.terrainType === 'mountain' &&
    stage.summitFinish === true}}
}
