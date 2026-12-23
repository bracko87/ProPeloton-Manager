import {readFileSync} from 'node:fs'
import {resolve,dirname,join} from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
const [fixture,engine,reference]=process.argv.slice(2)
const core=await import(pathToFileURL(resolve(engine)).href)
const {prepareVersionIMountainInput}=await import(pathToFileURL(resolve(dirname(engine),'prepare-version-i-mountain.mjs')).href)
const cases=JSON.parse(readFileSync(fixture,'utf8'))
const previous=readFileSync(reference,'utf8').split(/\r?\n/).filter(l=>l.trim().startsWith('{')).map(l=>JSON.parse(l))
assert.equal(cases.length,22)
let passed=0
for(const c of cases){
 try{
 const prior=previous.find(p=>p.name===c.name&&p.stage===c.stage_number&&p.label==='general')
 assert.ok(prior?.classification,'Missing reference classification')
 const {input}=prepareVersionIMountainInput(structuredClone(c.input),c.climbs)
 const r=core.runRaceEngine(input)
 assert.equal(r.validationPassed,true)
 assert.equal(r.replaySynchronization?.synchronized,true)
 assert.deepEqual(r.finishResolution.classification,prior.classification)
 passed++
 console.log('PASS '+c.name+' stage '+c.stage_number)
 }catch(e){console.log('FAIL '+c.name+' stage '+c.stage_number+': '+String(e).slice(0,2000));process.exitCode=1}
}
console.log('FINAL: '+passed+'/'+cases.length+' identical classifications; direct core and adapter test only')
