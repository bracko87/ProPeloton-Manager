// Compile the actual worker with the existing exact-pin/mock-I/O harness,
// then execute the calculation in Deno, not Node. Deno receives no network,
// subprocess, environment or filesystem write permissions.
import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { execFileSync } from 'node:child_process'
import { build } from 'esbuild'
import assert from 'node:assert/strict'
import { posix } from 'node:path'
const raw='https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/'
const gitRead=(sha,file)=>execFileSync('git',['show',sha+':'+file],{encoding:'utf8',maxBuffer:24*1024*1024})
const dir=mkdtempSync(join(tmpdir(),'pol-deno-'))
const harness=readFileSync('scripts/verify-pol-safe-resume-runtime.mjs','utf8')
const extract=(start,end)=>{
  const a=harness.indexOf(start),b=harness.indexOf(end,a)
  assert.ok(a>=0&&b>a,'Cannot locate harness section '+start)
  return harness.slice(a,b)
}
const parse=url=>{
  const m=url.slice(raw.length).match(/^([a-f0-9]{40})\/(.+)$/)
  assert.ok(m,'Unpinned source: '+url)
  return {sha:m[1],file:m[2]}
}
const pinnedPlugin={name:'exact-pins-and-isolated-io',setup(b){
  b.onResolve({filter:/^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\//},a=>{
    parse(a.path);return {path:a.path,namespace:'pinned'}
  })
  b.onResolve({filter:/^\./,namespace:'pinned'},a=>{
    const {sha,file}=parse(a.importer)
    return {path:raw+sha+'/'+posix.normalize(posix.join(posix.dirname(file),a.path)),namespace:'pinned'}
  })
  b.onLoad({filter:/.*/,namespace:'pinned'},a=>{
    const {sha,file}=parse(a.path)
    return {contents:gitRead(sha,file),loader:file.endsWith('.ts')?'ts':'js'}
  })
  b.onResolve({filter:/^(npm:|https:\/\/cdn\.jsdelivr\.net\/)/},a=>({path:a.path,namespace:'blocked-io'}))
  b.onLoad({filter:/.*/,namespace:'blocked-io'},()=>({contents:'export const createClient=()=>{throw Error("Network client forbidden")}; export const readMessage=()=>{throw Error("Unexpected encryption")}; export const decrypt=readMessage;',loader:'js'}))
}}
try{
  const worker=readFileSync('supabase/functions/universal-race-stage-safe-resume/index.ts','utf8')
  const call='await buildInput(supabase,stageId,runId)'
  assert.equal(worker.split(call).length,2)
  const entry=worker.replace(call,'await (globalThis as any).__polTestInput()')
  const end=entry.indexOf('Deno.serve(')
  assert.ok(end>0)
  await build({stdin:{contents:entry.slice(0,end)+'\nexport {executeStep};',loader:'ts',resolveDir:process.cwd()},outfile:join(dir,'worker.mjs'),bundle:true,platform:'neutral',format:'esm',plugins:[pinnedPlugin],logLevel:'error'})
  await build({entryPoints:['src/universal-race-engine/pointCrossingLaneFixture.ts'],outfile:join(dir,'fixture.mjs'),bundle:true,platform:'neutral',format:'esm',plugins:[pinnedPlugin],logLevel:'error'})
  let steps=extract('async function steps(', '\ntry{\n  const f=await fixture()')
  const replace=(a,b)=>{assert.equal(steps.split(a).length,2,'Unexpected harness structure: '+a);steps=steps.replace(a,b)}
  replace('serialized=\'{}\',expectedPin)', 'serialized=\'{}\',expectedPin,sharded=false)')
  replace("      case 'universal_race_stage_prepare_checkpoint_shards_v1': data={status:'prepared'}; break",`      case 'universal_race_stage_prepare_checkpoint_shards_v1': data={status:'prepared'}; break;
      case 'universal_race_stage_read_checkpoint_shards_v1': {
        const c=canonical(JSON.parse(saved)), frames=c.replayTimeline.checkpoints
        if(a.p_start===-1){
          delete c.replayTimeline.checkpoints
          data={status:'ready',checkpoint:c,frames:frames.length}
        }else data={status:'page',frames:frames.slice(a.p_start,a.p_start+a.p_limit)}
        break
      }`)
  replace("step,checkpoint_text:saved})","step,...(sharded&&step>=9?{checkpoint_sharded:true}:{checkpoint_text:saved})})")
  const runner=`import assert from 'node:assert/strict'
import process from 'node:process'
import {Buffer} from 'node:buffer'
import {executeStep} from './worker.mjs'
import * as f from './fixture.mjs'
const correctedBase='10aa4634882d0c8619a65c03595b960bde1c3996'
const correctedPilot='8decec6c4b7d1faf8045933a8086d2d27f8f38f3'
// PostgreSQL jsonb sorts object keys by length, then bytes. Approximate
// that serialization at the same mock shard boundary used by the worker.
function canonical(v){
  if(Array.isArray(v))return v.map(canonical)
  if(v&&typeof v==='object')return Object.fromEntries(Object.keys(v).sort((a,b)=>a.length-b.length||(a<b?-1:a>b?1:0)).map(k=>[k,canonical(v[k])]))
  return v
}
globalThis.fetch=()=>{throw Error('Network forbidden')}
console.log('DENO_VERSION',Deno.version.deno)
`+extract('function makeInput(', 'async function steps(')+steps+`
const lane=Deno.args[0], count=Number(Deno.args[1]), incident=Deno.args[2]==='true', sharded=Deno.args[3]==='true'
const input={...makeInput(f,lane,count),incidentModel:{enabled:incident}}
const output=await steps(executeStep,input,0,10,'{}',lane==='baseline_universal'?correctedBase:correctedPilot,sharded)
assert.ok(output.submitted)
console.log('DENO_PUBLICATION_PASS',JSON.stringify({lane,count,incident,sharded}))
`
  writeFileSync(join(dir,'runner.mjs'),runner)
  const failed=[]
  for(const [lane,count,incidents,shards] of [
    ['baseline_universal',72,false,false],
    ['baseline_universal',72,true,false],
    ['baseline_universal',12,false,true],
    ['experimental_mountain_v1',12,true,true],
    ['experimental_breakaway_v1',12,true,true]
  ]){
    try{execFileSync('deno',['run','--no-config','--no-prompt','--cached-only',join(dir,'runner.mjs'),lane,String(count),String(incidents),String(shards)],{stdio:'inherit'})}catch(error){failed.push({lane,count,incidents,shards,status:error.status})}
  }
  assert.deepEqual(failed,[],'Deno scenario failures')
}finally{rmSync(dir,{recursive:true,force:true})}
