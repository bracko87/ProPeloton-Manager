import {readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {pathToFileURL} from 'node:url'
import {Worker,isMainThread,workerData,parentPort} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {build} from './benchmark.mjs'
import {hash,label,read,runPair,validate} from './stage-pair.mjs'
import {report} from './stage-report.mjs'

const file=(dir,k)=>join(dir,k+'.json')
if(!isMainThread){
  const {dir,out,paths,pairs}=workerData
  const engines={A:await import(pathToFileURL(paths.A)),G:await import(pathToFileURL(paths.G))}
  const sources=new Map()
  for(const [key,n] of pairs){
    if(!sources.has(key))sources.set(key,read(file(dir,key)))
    runPair(sources.get(key),n,engines,out,key)
    parentPort.postMessage(1)
  }
}else{
  const [folder,prepared='.v1-sprint-review',count='100',jobs='4']=process.argv.slice(2)
  assert.ok(folder,'Supply the directory containing manifest.json')
  const dir=resolve(folder), n=Number(count), threads=Number(jobs)
  assert.ok(Number.isInteger(n)&&n>=1&&n<=100)
  assert.ok(Number.isInteger(threads)&&threads>=1&&threads<=8)
  const manifest=read(join(dir,'manifest.json'))
  const entries=manifest.map((m,i)=>{
    const key=label(i+1)
    assert.equal(key,m.key)
    assert.equal(hash(readFileSync(file(dir,key))),m.sha256,'Input mismatch '+key)
    const x=read(file(dir,key))
    validate(x)
    return {key,x}
  })
  assert.equal(entries.length,20)
  for(const pick of [x=>x.id,x=>x.run,x=>x.src.engine.deterministicSeed])
    assert.equal(new Set(entries.map(({x})=>pick(x))).size,entries.length)
  const engineDir=join(dir,'engines')
  mkdirSync(engineDir,{recursive:true})
  const paths=build(resolve(prepared),engineDir,true)
  const revision=hash(JSON.stringify([manifest,...[paths.A,paths.G].map(f=>hash(readFileSync(f))),
    ...['stage-pair.mjs','normalize.mjs','simulate.mjs'].map(f=>hash(readFileSync(new URL('./'+f,import.meta.url),'utf8').replace(/\r\n/g,'\n')))]))
  const out=join(dir,'runs-'+revision.slice(0,12))
  mkdirSync(out,{recursive:true})
  const work=Array.from({length:threads},()=>[])
  let todo=0
  for(let i=0;i<n;i++)for(const {key,x} of entries){
    const files=['A','G'].map(v=>join(out,key+'-'+i+'-'+v+'.json'))
    if(files.every(f=>existsSync(f)&&!read(f).error))continue
    work[todo++%threads].push([key,i])
  }
  console.log(entries.length,'verified stages.',todo,'seed pairs remaining.',out)
  let done=0
  await Promise.all(work.filter(p=>p.length).map(pairs=>new Promise((ok,fail)=>{
    const w=new Worker(new URL(import.meta.url),{workerData:{dir,out,paths,pairs}})
    w.on('message',()=>{if(++done%20===0||done===todo)console.log(done,'/',todo,'pairs processed')})
    w.on('error',fail)
    w.on('exit',code=>code===0?ok():fail(Error('Worker exit '+code)))
  })))
  const reportDir=join(dir,'report-'+revision.slice(0,12)+'-'+n)
  mkdirSync(reportDir,{recursive:true})
  const errors=report(entries,n,out,reportDir)
  writeFileSync(join(reportDir,'revision.txt'),revision+'\n')
  console.log('Report',reportDir)
  if(errors){console.error(errors,'engine errors. Rerun to retry.');process.exitCode=1}
}
