import {readFileSync} from 'node:fs'
import {resolve,dirname} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
import {selectRevision,verifyCheckpoint} from './revision-routing.mjs'
const [fixture,engine]=process.argv.slice(2)
const core=await import(pathToFileURL(resolve(engine)).href)
const {prepareVersionIMountainInput}=await import(pathToFileURL(resolve(dirname(engine),'prepare-version-i-mountain.mjs')).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
let passed=0
for(const c of cases){
 try{
 const {input}=prepareVersionIMountainInput(structuredClone(c.input),c.climbs)
 const phase9Modifiers=core.buildUniversalPhase9ModifierSummary(input)
 const calculationInput=core.applyUniversalPhase9ModifiersToInput(input,phase9Modifiers)
 const revision='private-mountain-correction-test-01',run='offline-run',stage=input.stage.stageId
 const route=selectRevision({stage,run,revision,lane:'v1_terrain_i'},stage,run,revision)
 const checkpoint=JSON.parse(JSON.stringify({sourceInput:input,calculationInput,phase9Modifiers,selectedEngineLaneV1:route.lane,selectedEngineSourceCommit:revision,terrainPilotRunId:run}))
 for(let step=1;step<=10;step++)verifyCheckpoint(route,step,run,checkpoint)
 const a=core.runRaceEngine(structuredClone(calculationInput))
 const b=core.runRaceEngine(structuredClone(checkpoint.calculationInput))
 for(const r of [a,b]){assert.equal(r.validationPassed,true);assert.equal(r.replaySynchronization?.synchronized,true)}
 assert.deepEqual(a.finishResolution.classification,b.finishResolution.classification)
 passed++
 console.log('PASS '+c.name+' stage '+c.stage_number)
 }catch(e){console.log('FAIL '+c.name+' stage '+c.stage_number+': '+String(e).slice(0,2000));process.exitCode=1}
}
console.log('FINAL: '+passed+'/'+cases.length+' phase9 and serialized checkpoint cases; offline core only')
