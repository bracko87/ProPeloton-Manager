import {variantI} from './variant-i.mjs'
import {finishH} from './finish-h.mjs'
import {copyFileSync,readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs'
import {resolve,join} from 'node:path'
import {pathToFileURL} from 'node:url'
import {Worker,isMainThread,workerData,parentPort} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {build} from './benchmark.mjs'
import {hash,label,read,runPair,validate} from './stage-pair.mjs'
import {report} from './stage-report.mjs'

const file=(dir,k)=>join(dir,k+'.json')
if(!isMainThread){
  const {dir,out,paths,pairs,variants}=workerData
  const engines={}
  for(const v of variants)engines[v]=await import(pathToFileURL(paths[v]))
  const sources=new Map()
  for(const [key,n] of pairs){
    if(!sources.has(key))sources.set(key,read(file(dir,key)))
    runPair(sources.get(key),n,engines,out,key)
    parentPort.postMessage(1)
  }
}else{
  const [folder,prepared='.v1-sprint-review',count='100',jobs='4',mode='AG']=process.argv.slice(2)
  assert.ok(['AG','AGH','AGHI'].includes(mode))
  const variants=[...mode]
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
  if(mode.includes('H')){
    paths.H=join(engineDir,'H.ts')
    writeFileSync(paths.H,finishH(readFileSync(paths.G,'utf8')))
  }
  if(mode==='AGHI'){
    paths.I=join(engineDir,'I.ts')
    writeFileSync(paths.I,variantI(readFileSync(paths.H,'utf8')))
  }
  const codeHash=f=>hash(readFileSync(new URL('./'+f,import.meta.url),'utf8').replace(/\r\n/g,'\n'))
  const revisionFor=(vs,pairHash)=>hash(JSON.stringify([manifest,...vs.map(v=>hash(readFileSync(paths[v]))),
    pairHash,codeHash('normalize.mjs'),codeHash('simulate.mjs')]))
  const revision=revisionFor(variants,codeHash('stage-pair.mjs'))
  // Reuse only results for these exact inputs, engines and original A/G driver.
  const legacy=revisionFor(['A','G'],'8090d53db6d40bfbb319058f23a29b6ba0bdc7133308d016896d0805b27e9202')
  const previous=join(dir,'runs-'+legacy.slice(0,12))
  const priorH=paths.H?join(dir,'runs-'+revisionFor(['A','G','H'],
    '702da7fe4305c0c8a84730e472b4046fc0bff65a8f04c71bc62ff287e20486dd').slice(0,12)):null
  const out=join(dir,'runs-'+revision.slice(0,12))
  mkdirSync(out,{recursive:true})
  const work=Array.from({length:threads},()=>[])
  const pending=Object.fromEntries(variants.map(v=>[v,0]))
  let todo=0
  for(let i=0;i<n;i++)for(const {key,x} of entries){
    const files=variants.map(v=>{
      const name=key+'-'+i+'-'+v+'.json'
      const dest=join(out,name)
      const src=priorH&&existsSync(join(priorH,name))?join(priorH,name)
        :v==='H'?null:join(previous,name)
      if(v!=='I'&&src&&!existsSync(dest)&&existsSync(src)){
        const y=read(src)
        const seed=x.src.engine.deterministicSeed+(i?'|terrain-v1|'+i:'')
        assert.ok(y.id===x.id&&y.n===i&&y.v===v&&y.seedHash===hash(seed))
        if(!y.error)copyFileSync(src,dest)
      }
      const ready=existsSync(dest)&&!read(dest).error
      if(!ready)pending[v]++
      return ready
    })
    if(files.every(Boolean))continue
    work[todo++%threads].push([key,i])
  }
  console.log(entries.length,'verified stages.',todo,'stage and seed combinations remaining.',out)
  console.log('Simulations remaining by engine',pending)
  let done=0
  await Promise.all(work.filter(p=>p.length).map(pairs=>new Promise((ok,fail)=>{
    const w=new Worker(new URL(import.meta.url),{workerData:{dir,out,paths,pairs,variants}})
    w.on('message',()=>{if(++done%20===0||done===todo)console.log(done,'/',todo,'combinations processed')})
    w.on('error',fail)
    w.on('exit',code=>code===0?ok():fail(Error('Worker exit '+code)))
  })))
  const reportDir=join(dir,'report-'+revision.slice(0,12)+'-'+n)
  mkdirSync(reportDir,{recursive:true})
  const errors=report(entries,n,out,reportDir,variants)
  writeFileSync(join(reportDir,'revision.txt'),revision+'\n')
  console.log('Report',reportDir)
  if(mode==='AGHI'){
    let checked=0
    const differences=[]
    for(const {key,x} of entries){
      const stage=x.src.stage
      if(stage.terrainType==='hilly'||(stage.terrainType==='flat'&&stage.finishType==='flat_finish'))continue
      for(let i=0;i<n;i++){
        const get=v=>read(join(out,key+'-'+i+'-'+v+'.json'))
        const h=get('H'),candidate=get('I')
        if(h.error||candidate.error)continue
        checked++
        if(JSON.stringify({...candidate,v:'H'})!==JSON.stringify(h))differences.push({key,seed:i})
      }
    }
    writeFileSync(join(reportDir,'preservation.json'),JSON.stringify({checked,differences},null,2))
    console.log('Mountain and control results checked',checked,'differences',differences.length)
    if(differences.length)process.exitCode=1
  }
  if(errors){console.error(errors,'engine errors. Rerun to retry.');process.exitCode=1}
}
