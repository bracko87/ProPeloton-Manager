import {readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {Worker,isMainThread,workerData,parentPort} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {build} from './benchmark.mjs'
import {variantI} from './variant-i.mjs'
import {finishH} from './finish-h.mjs'
import {lineCatch,physicalBridge} from './line-catch.mjs'
import {hash,label,read,runPair,validate} from './stage-pair.mjs'
if(!isMainThread){
  const {folder,engine,out,work,baseline,priorPath,rebuilt}=workerData
  const I=await import(pathToFileURL(engine))
  let prior
  for(const [key,n] of work){
    const src=read(join(folder,key+'.json'))
    const name=key+'-'+n+'-I.json'
    if(!existsSync(join(baseline,name))){
      prior??=await import(pathToFileURL(priorPath))
      runPair(src,n,{I:prior},rebuilt,key)
    }
    runPair(src,n,{I},out,key)
    parentPort.postMessage(1)
  }
}else{
  const [dir,prepared='.v1-sprint-review',jobs='4',mode='full']=process.argv.slice(2)
  const folder=resolve(dir),threads=Number(jobs)
  assert.ok(Number.isInteger(threads)&&threads>0&&threads<=8)
  assert.ok(['full','quick'].includes(mode))
  const manifest=read(join(folder,'manifest.json'))
  assert.equal(manifest.length,20)
  const engines=join(folder,'pilot-engines')
  mkdirSync(engines,{recursive:true})
  const paths=build(resolve(prepared),engines,true)
  const h=finishH(readFileSync(paths.G,'utf8')),i=variantI(h),j=physicalBridge(lineCatch(i))
  const codeHash=f=>hash(readFileSync(new URL('./'+f,import.meta.url),'utf8').replace(/\r\n/g,'\n'))
  const revision=hash(JSON.stringify([manifest,hash(readFileSync(paths.A)),hash(readFileSync(paths.G)),
    hash(h),hash(i),codeHash('stage-pair.mjs'),codeHash('normalize.mjs'),codeHash('simulate.mjs')]))
  assert.equal(revision,'d25ced3562b622b43a58dc3bee7ad13fc8fad2c05a5de9c2789090fe2f2c546e')
  const baseline=join(folder,'runs-'+revision.slice(0,12))
  const rebuilt=join(folder,'original-'+revision.slice(0,12))
  mkdirSync(rebuilt,{recursive:true})
  const priorPath=join(engines,'original.ts')
  writeFileSync(priorPath,i)
  const engine=join(engines,'line.ts')
  writeFileSync(engine,j)
  const out=join(folder,'line-'+hash(revision+j).slice(0,12))
  mkdirSync(out,{recursive:true})
  const tasks=[],ids=new Map()
  for(const [idx,{key,sha256}] of manifest.entries()){
    const file=join(folder,key+'.json')
    assert.equal(key,label(idx+1))
    assert.equal(hash(readFileSync(file)),sha256)
    const x=read(file)
    validate(x)
    ids.set(key,x.id)
    for(let n=0;n<100;n++)if(mode==='full'||key==='04'&&[6,8,68].includes(n)||key==='12'&&n===0)tasks.push([key,n])
  }
  const get=(d,key,n)=>join(d,key+'-'+n+'-I.json')
  const work=Array.from({length:threads},()=>[])
  let todo=0,done=0
  for(const [k,n] of tasks){
    const dest=get(out,k,n)
    if(!existsSync(dest)||read(dest).error||(!existsSync(get(baseline,k,n))&&!existsSync(get(rebuilt,k,n))))work[todo++%threads].push([k,n])
  }
  console.log('Version I replay checks remaining',todo)
  await Promise.all(work.filter(w=>w.length).map(w=>new Promise((ok,fail)=>{
    const worker=new Worker(new URL(import.meta.url),{workerData:{folder,engine,out,work:w,baseline,priorPath,rebuilt}})
    worker.on('message',()=>{if(++done%100===0||done===todo)console.log(done,'/',todo)})
    worker.on('error',fail)
    worker.on('exit',code=>code===0?ok():fail(Error('Worker exit '+code)))
  })))
  const report={checked:0,fixed:[],remaining:[],regressions:[],sportingChanges:[],
    originalRawFailures:0,originalStep9Failures:0,rawFailures:0,step9Failures:0,stages:{}}
  for(const [k,n] of tasks){
    const file=existsSync(get(baseline,k,n))?get(baseline,k,n):get(rebuilt,k,n)
    assert.ok(existsSync(file),'Missing original I result '+file)
    const {raw:r,normalized:s,...old}=read(file)
    const {raw,normalized,...after}=read(get(out,k,n))
    assert.ok(!old.error&&!after.error,'Simulation error '+k+' '+n)
    const id=k+'-'+n
    assert.equal(after.id,ids.get(k))
    assert.equal(after.n,n)
    assert.equal(after.v,'I')
    assert.ok(after.seedHash&&after.ranks.length)
    if(JSON.stringify(old)!==JSON.stringify(after))report.sportingChanges.push(id)
    const row=report.stages[k]??={checked:0,prior:0,revised:0}
    row.checked++
    if(!r.pass)report.originalRawFailures++
    if(!s.pass){report.originalStep9Failures++;row.prior++}
    if(!raw.pass)report.rawFailures++
    if(!normalized.pass){report.step9Failures++;row.revised++}
    if((r.pass&&!raw.pass)||(s.pass&&!normalized.pass))report.regressions.push(id)
    if(!raw.pass||!normalized.pass)report.remaining.push(id)
    else if(!r.pass||!s.pass)report.fixed.push(id)
    report.checked++
  }
  writeFileSync(join(out,mode+'.json'),JSON.stringify(report,null,2))
  for(const [key,value] of Object.entries(report))if(key!=='stages')console.log(key,Array.isArray(value)?value.length:value)
  for(const n of [6,8,68])assert.ok(report.fixed.includes('04-'+n))
  assert.ok(report.fixed.includes('12-0'))
  assert.deepEqual(report.regressions,[])
  assert.deepEqual(report.sportingChanges,[])
  console.log('PASS replay regression and classification comparison',out)
  if(report.step9Failures)console.log('Unresolved replays remain. Keep the official pilot disabled.')
}
