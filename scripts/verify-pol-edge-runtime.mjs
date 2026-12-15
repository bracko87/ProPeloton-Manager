// Run actual calculation code in a self-hosted Supabase Edge Runtime.
// Synthetic input only, no secrets, no production URLs, mock RPC storage.
import assert from 'node:assert/strict'
import { readFileSync, mkdtempSync, mkdirSync, writeFileSync, rmSync, chmodSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join,posix } from 'node:path'
import { execFileSync } from 'node:child_process'
import { build } from 'esbuild'
const dir=mkdtempSync(join(tmpdir(),'pol-edge-'))
const name='pol-edge-runtime-test'
const port=19000
const image='supabase/edge-runtime@sha256:2781daf92394db91f7e94129cc3d04ec474ad16a8fe64b3fbeef6e7d557ab120'
const raw='https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/'
const gitRead=(sha,file)=>execFileSync('git',['show',sha+':'+file],{encoding:'utf8',maxBuffer:24*1024*1024})
const parse=url=>{const m=url.slice(raw.length).match(/^([a-f0-9]{40})\/(.+)$/);assert.ok(m);return {sha:m[1],file:m[2]}}
const pins={name:'exact-pins-mock-io',setup(b){
  b.onResolve({filter:/^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\//},a=>{parse(a.path);return {path:a.path,namespace:'pinned'}})
  b.onResolve({filter:/^\./,namespace:'pinned'},a=>{const {sha,file}=parse(a.importer);return {path:raw+sha+'/'+posix.normalize(posix.join(posix.dirname(file),a.path)),namespace:'pinned'}})
  b.onLoad({filter:/.*/,namespace:'pinned'},a=>{const {sha,file}=parse(a.path);return {contents:gitRead(sha,file),loader:file.endsWith('.ts')?'ts':'js'}})
  b.onResolve({filter:/^(npm:|https:\/\/cdn\.jsdelivr\.net\/)/},a=>({path:a.path,namespace:'blocked'}))
  b.onLoad({filter:/.*/,namespace:'blocked'},()=>({contents:'export const createClient=()=>{throw Error("Network forbidden")}; export const readMessage=()=>{throw Error("Encryption not exercised")}; export const decrypt=readMessage;',loader:'js'}))
}}
const docker=(...args)=>execFileSync('docker',args,{encoding:'utf8',maxBuffer:24*1024*1024})
const workerDir=join(dir,'worker'),mainDir=join(dir,'main')
chmodSync(dir,0o755);mkdirSync(workerDir);mkdirSync(mainDir)
const harness=readFileSync('scripts/verify-pol-safe-resume-runtime.mjs','utf8')
const extract=(a,b)=>{const i=harness.indexOf(a),j=harness.indexOf(b,i);assert.ok(i>=0&&j>i);return harness.slice(i,j)}
try{
  const source=readFileSync('supabase/functions/universal-race-stage-safe-resume/index.ts','utf8')
  const call='await buildInput(supabase,stageId,runId)'
  assert.equal(source.split(call).length,2)
  const entry=source.replace(call,'await (globalThis as any).__polTestInput()')
  const stop=entry.indexOf('Deno.serve(');assert.ok(stop>0)
  await build({stdin:{contents:entry.slice(0,stop)+'\nexport {executeStep};',loader:'ts',resolveDir:process.cwd()},outfile:join(workerDir,'worker.mjs'),bundle:true,platform:'neutral',format:'esm',plugins:[pins],logLevel:'error'})
  await build({entryPoints:['src/universal-race-engine/pointCrossingLaneFixture.ts'],outfile:join(workerDir,'fixture.mjs'),bundle:true,platform:'neutral',format:'esm',plugins:[pins],logLevel:'error'})
  writeFileSync(join(mainDir,'index.ts'),`Deno.serve(async req=>{
    if(new URL(req.url).pathname==='/health')return new Response('ok')
    try{
      const worker=await EdgeRuntime.userWorkers.create({
        servicePath:'/services/worker',memoryLimitMb:256,workerTimeoutMs:150000,
        cpuTimeSoftLimitMs:2000,cpuTimeHardLimitMs:2000,forceCreate:true,
        noModuleCache:false,envVars:[]
      })
      return await worker.fetch(req)
    }catch(error){return new Response(String(error),{status:500})}
  })`)
  writeFileSync(join(workerDir,'index.ts'),`import {executeStep} from './worker.mjs'
import * as f from './fixture.mjs'
`+extract('function makeInput(', 'async function steps(')+`
const check=(condition,message)=>{if(!condition)throw Error(message)}
const canonical=v=>Array.isArray(v)?v.map(canonical):v&&typeof v==='object'?Object.fromEntries(Object.keys(v).sort((a,b)=>a.length-b.length||(a<b?-1:a>b?1:0)).map(k=>[k,canonical(v[k])])):v
const rankRows=rows=>JSON.stringify(rows.filter(r=>r.pointsAwarded>0||r.bonusSecondsAwarded>0).map(r=>[r.riderId,r.rank,r.pointsAwarded,r.bonusSecondsAwarded]).sort((a,b)=>a[1]-b[1]))
globalThis.fetch=()=>{throw Error('Network forbidden inside test worker')}
Deno.serve(async req=>{
  try{
    const p=new URL(req.url).searchParams,lane=p.get('lane'),count=Number(p.get('count')),step=Number(p.get('step'))
    const sharded=p.get('sharded')==='true'&&step>=9
    const input={...makeInput(f,lane,count),incidentModel:{enabled:p.get('incident')==='true'}}
    const pin=lane==='baseline_universal'?'10aa4634882d0c8619a65c03595b960bde1c3996':'8decec6c4b7d1faf8045933a8086d2d27f8f38f3'
    globalThis.__polTestInput=async()=>({input,scenario:false})
    let saved=await req.text(),nextStep=step,chunks=[],submitted=null,completed=0,shardData=null
    const fake={rpc:async(name,a)=>{
      let data
      switch(name){
        case 'universal_race_stage_survival_heartbeat_v1':data={};break
        case 'universal_race_stage_save_safe_step_v2':saved=a.p_checkpoint_text;nextStep=a.p_next_step;data={status:'saved'};break
        case 'universal_race_stage_write_checkpoint_chunk_v1':check(a.p_chunk_index===chunks.length,'chunk order');chunks.push(a.p_chunk_text);data={status:'saved_chunk'};break
        case 'universal_race_stage_finalize_checkpoint_chunks_v1':check(a.p_chunk_count===chunks.length,'chunk count');saved=chunks.join('');chunks=[];nextStep=a.p_next_step;data={status:'saved'};break
        case 'universal_race_stage_prepare_checkpoint_shards_v1':data={status:'prepared'};break
        case 'universal_race_stage_read_checkpoint_shards_v1':{
          const c=shardData??(shardData=canonical(JSON.parse(saved))),frames=c.replayTimeline.checkpoints
          if(a.p_start===-1){const {checkpoints,...timeline}=c.replayTimeline;data={status:'ready',checkpoint:{...c,replayTimeline:timeline},frames:frames.length}}
          else data={status:'page',frames:frames.slice(a.p_start,a.p_start+a.p_limit)}
          break
        }
        case 'universal_race_stage_submit_chunked_calculation_v1':
          check(a.p_chunk_count===chunks.length&&!submitted,'submission count')
          submitted=JSON.parse(chunks.join(''));chunks=[];data={status:'submitted'};break
        case 'universal_race_stage_complete_safe_mode_v2':check(!!submitted,'complete before submit');completed++;data={status:'completed'};break
        default:throw Error('Unexpected RPC '+name)
      }
      return {data,error:null}
    }}
    const start=performance.now()
    const result=await executeStep(fake,{stage_id:input.stage.stageId,simulation_run_id:'pol-test',lease_token:'pol-test',step,...(sharded?{checkpoint_sharded:true}:{checkpoint_text:saved})})
    if(step===10){
      check(result.status==='completed'&&completed===1&&submitted,'submission incomplete')
      check(submitted.verification.primarySourceCommit===pin,'source changed')
      const u=submitted.universalResult
      check(u.finishResolution.classification.length===count,'incomplete classification')
      for(const battle of u.intermediatePointBattles.battles){
        const point=input.points.find(p=>p.pointId===battle.pointId)
        if(!point||point.isFinishPoint||Math.abs(point.kmFromStart-input.stage.distanceKm)<=0.25)continue
        const expected=rankRows(battle.rankings)
        const marker=u.replayTimeline.checkpoints.findIndex(f=>f.checkpointId.endsWith('|replay|point-'+battle.pointId))
        const appearances=u.replayTimeline.checkpoints.flatMap((f,i)=>f.intermediateResults.filter(e=>e.pointId===battle.pointId).map(e=>({i,e})))
        check(appearances.length>0&&appearances.every(({i,e})=>i>=marker&&rankRows(e.rankings)===expected),'replay awards mismatch '+battle.pointId)
        check(rankRows(submitted.publication.pointResults.filter(r=>r.pointId===battle.pointId))===expected,'official points mismatch '+battle.pointId)
      }
      return Response.json({status:'completed',riders:count,lane,sharded,elapsedMs:Math.round(performance.now()-start)})
    }
    check(result.status==='step_completed'&&(nextStep===step+1||step===9&&nextStep===9),'step failed')
    check(JSON.parse(saved).selectedEngineSourceCommit===pin,'checkpoint source changed')
    return new Response(saved,{headers:{'x-next-step':String(nextStep),'x-step-ms':String(Math.round(performance.now()-start))}})
  }catch(error){return new Response(String(error),{status:500})}
})
`)
  console.log(docker('pull',image))
  console.log('EDGE_IMAGE',docker('image','inspect',image,'--format','{{index .RepoDigests 0}}').trim())
  docker('run','-d','--name',name,'-p','127.0.0.1:'+port+':9000','-v',dir+':/services:ro',image,'start','--main-service','/services/main')
  let ready=false
  for(let i=0;i<60;i++){
    try{execFileSync('curl',['--noproxy','*','--silent','--fail','--max-time','3','http://127.0.0.1:'+port+'/health'],{stdio:'pipe'});ready=true;break}catch{}
    await new Promise(resolve=>setTimeout(resolve,1000))
  }
  assert.ok(ready,'Edge Runtime not ready')
  const failures=[]
  for(const [lane,count,incident,sharded] of [
    ['baseline_universal',72,true,true],
    ['baseline_universal',96,true,false],
    ['experimental_mountain_v1',72,true,true],
    ['experimental_breakaway_v1',72,true,true]
  ]){
    let checkpoint='{}',step=0,attempt=0
    try{
      while(step<=10){
        assert.ok(++attempt<100)
        const q=new URLSearchParams({lane,count:String(count),incident:String(incident),sharded:String(sharded),step:String(step)})
        const start=performance.now()
        const headerFile=join(dir,'response-headers.txt')
        const body=execFileSync('curl',['--noproxy','*','--silent','--show-error','--max-time','40','--dump-header',headerFile,'--data-binary','@-','http://127.0.0.1:'+port+'/worker?'+q],{input:checkpoint,encoding:'utf8',maxBuffer:32*1024*1024})
        const headers=readFileSync(headerFile,'utf8')
        assert.match(headers,/^HTTP\/\S+ 200\b/m,'Worker HTTP failure at step '+step+': '+body.slice(0,2000))
        const getHeader=key=>headers.match(new RegExp('^'+key+':\\s*([^\\r\\n]+)','im'))?.[1]
        console.log('EDGE_STEP',JSON.stringify({lane,count,step,wallMs:Math.round(performance.now()-start),workerMs:Number(getHeader('x-step-ms')),bytes:Buffer.byteLength(body)}))
        if(step===10){assert.equal(JSON.parse(body).status,'completed');console.log('EDGE_PUBLICATION_PASS',body);break}
        checkpoint=body;step=Number(getHeader('x-next-step'));assert.ok(Number.isInteger(step))
      }
    }catch(e){failures.push({lane,count,step,error:String(e)});console.error('EDGE_SCENARIO_FAILURE',JSON.stringify(failures.at(-1)))}
  }
  assert.deepEqual(failures,[])
}finally{
  try{execFileSync('docker',['logs',name],{stdio:'inherit'})}catch{}
  try{docker('rm','-f',name)}catch{}
  rmSync(dir,{recursive:true,force:true})
}
