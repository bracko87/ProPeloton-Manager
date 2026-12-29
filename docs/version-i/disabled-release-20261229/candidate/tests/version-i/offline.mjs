import {readFileSync,writeFileSync,mkdtempSync,rmSync,cpSync,existsSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import {join,resolve,basename} from 'node:path'
import {tmpdir} from 'node:os'
import {pathToFileURL} from 'node:url'
const root=resolve(import.meta.dirname,'../../supabase/functions')
const dir=mkdtempSync(join(tmpdir(),'version-i-'))
process.on('exit',()=>rmSync(dir,{recursive:true,force:true}))
const deps=join(dir,'deps')
cpSync(process.env.VERSION_I_TEST_DEPS || resolve(import.meta.dirname,'../../../deps'),deps,{recursive:true})
const baseline='runRaceEngineReplayCpuOptimizedPointCrossingV1.ts'
const get=p=>readFileSync(p,'utf8')
writeFileSync(join(deps,'baseline',baseline),get(join(deps,baseline)).replace(/https:\/\/raw.githubusercontent.com\/bracko87\/ProPeloton-Manager\/92de26698126e646f6ecc4ae74455bfc831e66c2\/src\/universal-race-engine\//g,'./'))
cpSync(join(root,'_shared'),join(dir,'_shared'),{recursive:true})
// Only Deno's request handler, external clients and unused historical imports are excluded.
// Missing imports used by a tested path raise ReferenceError.
export async function worker(kind,entry) {
  const name='universal-race-'+(kind==='checkpoint-recovery'?kind:'stage-'+kind)
  const out=join(dir,name)
  cpSync(join(root,name),out,{recursive:true})
  const path=join(out,'index.ts')
  const src=get(path)
  stripTypeScriptTypes(src)
  let code=src.split('\nDeno.serve(')[0]
  if(kind==='checkpoint-recovery'){
    code=code.slice(0,code.indexOf('const url='))+code.slice(code.indexOf('async function recover')).replace('recover(ids:any)','recover(ids:any, rpc:any)')
  }else{
    code=code.replace(/^import ([^;]+?) from "(https:[^"]+|npm:[^"]+)";/gm,(stmt,spec,url)=>{
      const file=basename(url)
      if(kind!=='safe-resume' && file!=='mountainEnginePilotV1.ts')return ''
      if(file==='runRaceEngine.ts' && !url.includes('/878aa8ae'))return ''
      if(!existsSync(join(deps,file)))return ''
      return 'import '+spec+' from "../deps/'+(file===baseline?'baseline/':'')+file+'";'
    })
  }
  writeFileSync(path,code+'\nexport { '+entry+' };\n')
  return (await import(pathToFileURL(path).href))[entry]
}
