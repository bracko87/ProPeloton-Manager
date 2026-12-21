import {replayStability} from "./replay-stability.mjs"
import {execFileSync} from 'node:child_process'
import {mkdirSync,readFileSync,writeFileSync,mkdtempSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {stripTypeScriptTypes} from 'node:module'
import assert from 'node:assert/strict'
import {hash} from './stage-pair.mjs'
import {build} from './benchmark.mjs'
import {variantI} from './variant-i.mjs'
import {finishH} from './finish-h.mjs'
import {lineCatch,physicalBridge} from './line-catch.mjs'
import {patchWorker,workers} from './release-universal-workers.mjs'
// Universal runtime tests are separate; this builder checks source and package integrity only.
const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:4000000})
const base=git('rev-parse',process.argv[4]||'16c0ecd5').trim()
const revision=git('rev-parse','HEAD').trim()
assert.match(revision,/^[0-9a-f]{40}$/)
const dir='docs/private-review/v1-sprint/'
git('diff','--quiet','HEAD','--',dir)
const data=resolve(process.argv[2])
const root=mkdtempSync(join(data,'disabled-release-'))
const work=join(root,'build')
mkdirSync(work)
const paths=build(resolve(process.argv[3]||'.v1-sprint-review'),work,true)
const prior=variantI(finishH(readFileSync(paths.G,'utf8')))
assert.equal(hash(prior),'540ae4adccaff4ae4b0d6967db8c68fa12bf56c72a4fc184e7de6366827dc856')
const priorPath=join(work,'prior.ts')
writeFileSync(priorPath,prior)
const line=replayStability(physicalBridge(lineCatch(prior)))
assert.equal(hash(line),'413dab4db12944cbf917367c05cead906763fa36942c94efdfcdfc6ca25150d0')
const recovery=git('show','ed919bdf870f3c8a081eba9b5e36806d284b289c:src/universal-race-engine/applyUniversalBreakawayRecoveryV2.mjs')
assert.equal(hash(recovery),'498f6f55c8db2d5eef358e4927d0e0c668301521f6dad31854748589471f2f49')
const recoveryPath=join(work,'recovery.mjs')
writeFileSync(recoveryPath,recovery)
const deps=['pointCrossingOrderV1','roadStageWinningTimeV1','roadScenarioPhysicalDirectorV1',
  'summitFinishSelectivityV1','summitFinishPhysicalHandoffV1','replayPhysicalStateV16']
const route=git('show',revision+':'+dir+'release-route.ts').replace('__PILOT_REVISION__',revision)
const manifest={revision,base,enabled:false,files:{},
  runtimeVerified:false}
function put(path,content){
  if(path.endsWith('.ts'))stripTypeScriptTypes(content)
  writeFileSync(join(root,path),content)
  manifest.files[path]=hash(content)
}
for(const side of ['candidate','rollback']){
  mkdirSync(join(root,side,'supabase'),{recursive:true})
  // Match all four existing service workers. Each still checks the existing
  // worker credential inside its own request handler.
  const functions=Object.keys(workers).map(k=>
    '[functions.universal-race-stage-'+k+']\nverify_jwt = false\n'+
    (k==='runner'?'import_map = "./functions/universal-race-stage-runner/import_map.json"\n':''))
  put(side+'/supabase/config.toml','project_id = "ppm-v1-release-review"\n\n'+functions.join('\n'))
}
for(const key of Object.keys(workers)){
  const rel='supabase/functions/universal-race-stage-'+key+'/'
  const before=git('show',base+':'+rel+'index.ts')
  const after=patchWorker(key,before)
  const handler=before.indexOf('Deno.serve(')
  assert.ok(handler>=0&&before.slice(handler).includes('await authorized(supabase,'))
  assert.ok(after.endsWith(before.slice(handler)),'Changed request handler '+key)
  for(const side of ['candidate','rollback']){
    const dest=side+'/'+rel
    mkdirSync(join(root,dest),{recursive:true})
    put(dest+'index.ts',side==='candidate'?after:before)
    if(key==='runner')put(dest+'import_map.json','{"imports":{}}')
  }
  put('candidate/'+rel+'release-route.ts',route)
  if(key==='safe-resume'){
    const engine='candidate/'+rel+'line.ts'
    put(engine,line)
    for(const name of deps)put('candidate/'+rel+name+'.ts',readFileSync(join(work,name+'.ts'),'utf8'))
    // No claim of runtime compatibility from package generation.
  }
}
for(const file of ['release-reservation-draft.sql','release-interface-draft.sql'])
  put(file,git('show',revision+':'+dir+file))
for(const [path,digest] of Object.entries(manifest.files))
  assert.equal(hash(readFileSync(join(root,path))),digest,'Package readback failed '+path)
for(const [key,digest] of Object.entries(workers))
  assert.equal(manifest.files['rollback/supabase/functions/universal-race-stage-'+key+'/index.ts'],digest)
writeFileSync(join(root,'manifest.json'),JSON.stringify(manifest,null,2))
console.log('PASS offline release package integrity and rollback',revision,root)
console.log('No SQL or deployment executed.')
