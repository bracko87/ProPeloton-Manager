import {execFileSync} from 'node:child_process'
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
import {Worker,isMainThread,workerData} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {pins,correct} from './prepare.mjs'
import {terrainFinish} from './finish.mjs'
import {balance} from './balance.mjs'
import {batch,inputs} from './run.mjs'
import {summarize} from './summary.mjs'
import {fullContact,noMountainSprintCommand} from './sensitivity.mjs'
import {withContinuity} from './continuity.mjs'

const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:4000000})
const digest=s=>createHash('sha256').update(s).digest('hex')
const script=fileURLToPath(import.meta.url)

export function build(root,out,extra) {
  const versions={}
  for(const [k,[sha,,blob]] of Object.entries(pins)){
    const base=join(root,k,'original-'+k+'.ts')
    assert.equal(git('hash-object','--no-filters',base).trim(),blob)
    const a=readFileSync(base,'utf8')
    const b=readFileSync(join(root,k,k+'.ts'),'utf8')
    assert.equal(b,correct(a),'Unexpected sprint source '+k)
    const c=balance(b)
    if(k==='safe') {
      Object.assign(versions,{A:a,B:b,C:c})
      if(extra)Object.assign(versions,{D:fullContact(c),E:noMountainSprintCommand(c),F:withContinuity(c),G:terrainFinish(c)})
    }
    if(extra) writeFileSync(join(out,'candidate-'+k+'.ts'),terrainFinish(c))
  }
  // The benchmark calls no remote modules. Reconstruct the frozen Safe
  // Resume dependency graph using only objects already in the checkout.
  const paths={},deps=new Map()
  deps.set('pointCrossingOrderV1.ts',pins.safe[0])
  for(const [v,source] of Object.entries(versions)){
    const local=source.replace(/https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\/([0-9a-f]{40})\/src\/universal-race-engine\/(\w+\.ts)/g,
      (_,sha,file)=>{
        if(deps.has(file))assert.equal(deps.get(file),sha)
        deps.set(file,sha)
        return './'+file
      })
    paths[v]=join(out,v+'.ts')
    writeFileSync(paths[v],local)
  }
  for(const [file,sha] of deps)
    writeFileSync(join(out,file),git('show',sha+':src/universal-race-engine/'+file))
  return paths
}

if(!isMainThread && workerData?.tasks){
  const {dir,out,paths,tasks}=workerData
  await batch(dir,out,paths,tasks)
}else if(isMainThread && process.argv[1] && resolve(process.argv[1])===script){
  const [, ,folder,prepared='.v1-sprint-review',count='100',jobs='3',mode='standard']=process.argv
  if(!folder)throw Error('Supply the private directory with both snapshots and coffee-stage4-roles.json')
  const dir=resolve(folder), n=Number(count), threads=Number(jobs)
  assert.ok(Number.isInteger(n)&&n>=1&&n<=100)
  assert.ok(Number.isInteger(threads)&&threads>=1&&threads<=6)
  assert.ok(['standard','extra'].includes(mode))
  const {input,source,roles}=inputs(dir)
  const version=digest(JSON.stringify([input,source,[...roles],mode,
    ...['benchmark.mjs','run.mjs','balance.mjs','finish.mjs','simulate.mjs','normalize.mjs','sensitivity.mjs','continuity.mjs','prepare.mjs','terrain.ts'].map(
      f=>readFileSync(new URL('./'+f,import.meta.url),'utf8').replace(/\r\n/g,'\n'))]))
  const out=join(dir,'v1-results-'+version.slice(0,16))
  mkdirSync(out,{recursive:true})
  const paths=build(resolve(prepared),out,mode==='extra')
  const variants=Object.keys(paths)
  const work=Array.from({length:Math.min(threads,n)},()=>[])
  for(let i=0;i<n;i++)for(const v of variants)work[i%work.length].push([v,i])
  console.log('Private output',out)
  await Promise.all(work.map(tasks=>new Promise((ok,fail)=>{
    const worker=new Worker(script,{workerData:{dir,out,paths,tasks}})
    worker.on('error',fail)
    worker.on('exit',code=>code===0?ok():fail(Error('Worker exit '+code)))
  })))
  summarize(out,n,variants)
  console.log('Complete. Review summary.json and failed replay cases before drawing conclusions.')
}
