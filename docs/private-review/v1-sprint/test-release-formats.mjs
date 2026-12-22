import {readFileSync,writeFileSync,unlinkSync,existsSync} from 'node:fs'
import {resolve,join,relative,dirname} from 'node:path'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
const root=resolve(process.argv[2])
const manifest=JSON.parse(readFileSync(join(root,'manifest.json'),'utf8'))
assert.equal(manifest.enabled,false)
const rel='candidate/supabase/functions/universal-race-stage-safe-resume/line.ts'
const engine=join(root,rel)
assert.equal(createHash('sha256').update(readFileSync(engine)).digest('hex'),manifest.files[rel])
const source=resolve('src/universal-race-engine/runRaceEngine.test.ts')
const temp=resolve('src/universal-race-engine/versionIReleaseFormats.test.ts')
assert.ok(!existsSync(temp),'Temporary test already exists')
const name='keeps Phase 10 status and replay synchronization valid for ITT, prologue, TTT and pair time trial'
let code=readFileSync(source,'utf8')
const start=code.indexOf("it('"+name+"'")
assert.ok(start>=0)
const end=code.indexOf("\n  it(",start+1)
assert.ok(end>start)
const block=code.slice(start,end)
assert.equal(block.split('const result = runRaceEngine(input)').length,2)
const patched=block.replace('const result = runRaceEngine(input)','const result = runCandidate(input as any)')
let spec=relative(dirname(temp),engine).replaceAll('\\','/')
if(!spec.startsWith('.'))spec='./'+spec
code='import { runRaceEngine as runCandidate } from '+JSON.stringify(spec)+'\n'+code.slice(0,start)+patched+code.slice(end)
const vitest=resolve('node_modules/vitest/vitest.mjs')
assert.ok(existsSync(vitest),'Local Vitest dependency missing')
writeFileSync(temp,code,{flag:'wx'})
try {
 execFileSync(process.execPath,[vitest,'run',relative(process.cwd(),temp),'-t',name],{stdio:'inherit'})
 console.log('PASS packaged Version I cross-format engine test (ITT, prologue, TTT, pair TT); no worker persistence or deployment')
} finally {unlinkSync(temp)}
