import assert from 'node:assert/strict'
import {activateVersionISummitSelectivity as activate} from '../../../../src/universal-race-engine/versionISummitActivation.ts'
for(const lane of ['baseline_universal','experimental_mountain_v1','v1_terrain_i']){
 for(const stageFormat of ['road_race','individual_time_trial']){
  for(const terrainType of ['mountain','hilly','flat']){
   for(const summitFinish of [true,false]){
    const input={stage:{stageFormat,terrainType,summitFinish,summitFinishSelectivityV1:false}}
    const result=activate(input,lane)
    assert.equal(result.stage.summitFinishSelectivityV1,lane==='v1_terrain_i'&&stageFormat==='road_race'&&terrainType==='mountain'&&summitFinish)
    assert.equal(input.stage.summitFinishSelectivityV1,false)
    if(lane!=='v1_terrain_i')assert.equal(result,input)
   }
  }
 }
}
console.log('36 activation and isolation cases passed')
