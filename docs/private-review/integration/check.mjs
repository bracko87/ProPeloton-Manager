import assert from 'node:assert/strict'
import { readRoute, checkResume, requireEligible, lane, revision } from './routing.ts'
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
const stageId='stage', runId='run'
const pin={stageId,runId,lane,sourceCommit:revision}
const checkpoint={mountainPin:pin,selectedEngineLaneV1:lane,selectedEngineSourceCommit:revision}
const stage={stageId,stageFormat:'road_race',terrainType:'mountain',finishType:'flat_finish',summitFinish:false}
assert.equal(readRoute(pin,stageId,runId),true)
assert.equal(readRoute({stageId,runId,lane:'existing_routing',sourceCommit:null},stageId,runId),false)
for (const invalid of [null,{}, {...pin,runId:'other'}, {...pin,stageId:'other'}, {...pin,lane:'unknown'}, {...pin,sourceCommit:'0'.repeat(40)}])
  assert.throws(()=>readRoute(invalid,stageId,runId))
requireEligible(stage,stageId,false)
assert.throws(()=>requireEligible(stage,stageId,true))
for (const changed of [{stageId:'other'},{stageFormat:'itt'},{terrainType:'flat'},{summitFinish:true},{finishType:'summit'}])
  assert.throws(()=>requireEligible({...stage,...changed},stageId,false))
checkResume(true,{},0,stageId,runId)
assert.throws(()=>checkResume(true,checkpoint,0,stageId,runId))
for(let step=1;step<=10;step++){
  checkResume(true,checkpoint,step,stageId,runId)
  checkResume(false,{selectedEngineLaneV1:'baseline_universal'},step,stageId,runId)
  assert.throws(()=>checkResume(false,checkpoint,step,stageId,runId))
  for(const changed of [{mountainPin:undefined},{selectedEngineLaneV1:'baseline_universal'},
    {selectedEngineSourceCommit:'old'},{mountainPin:{...pin,runId:'different'}}])
    assert.throws(()=>checkResume(true,{...checkpoint,...changed},step,stageId,runId))
}
for (const name of ['runner','pass1-resume','pass2-resume','safe-resume']) {
  const source=readFileSync('supabase/functions/universal-race-stage-'+name+'/index.ts','utf8')
  stripTypeScriptTypes(source)
  assert.match(source,/import \{[^}]*\brevision\b[^}]*\} from "[^"]+routing\.ts"/)
  assert.match(source,/readRoute\(pin, stageId,/)
  if(name!=='pass1-resume') assert.ok(source.includes('/'+revision+'/src/universal-race-engine/runMountainRebalance'))
}
console.log('PASS worker syntax, stage eligibility, run binding, checkpoints 0–10')
