import {readFileSync,writeFileSync,cpSync,mkdirSync,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'
import {patchDelegatingWorker} from './patch-delegating-workers.mjs'
const [source,destination,revision]=process.argv.slice(2)
if(!source||!destination||!revision)throw Error('Usage: source functions directory, new destination, candidate revision')
const src=resolve(source),out=resolve(destination),here=import.meta.dirname
if(existsSync(out)||out===src||out.startsWith(src+'/')||out.startsWith(src+'\\'))throw Error('Unsafe destination')
const safe='universal-race-stage-safe-resume'
const workers=[['universal-race-stage-pass1-resume','pass1'],['universal-race-stage-pass2-resume','pass2'],['universal-race-stage-runner','runner']]
const prepared=workers.map(([name,kind])=>({name,index:patchDelegatingWorker(readFileSync(join(src,name,'index.ts'),'utf8'),kind)}))
mkdirSync(out)
execFileSync(process.execPath,[join(here,'assemble-dual-worker.mjs'),join(src,safe),join(out,safe),join(here,'safe-resume.dual-revision.index.ts'),join(here,'prepare-version-i-mountain.mjs'),revision],{stdio:'inherit'})
for(const {name,index} of prepared){
 const dir=join(out,name)
 cpSync(join(src,name),dir,{recursive:true,errorOnExist:true,force:false})
 writeFileSync(join(dir,'index.ts'),index)
 for(const f of ['revision-routing.mjs','worker-route-adapter.mjs','candidate-revision.mjs'])cpSync(join(out,safe,f),join(dir,f))
}
writeFileSync(join(out,'PRIVATE-NOT-FOR-DEPLOYMENT.txt'),'Unverified candidate. Do not deploy. Revision '+revision)
console.log('Four private workers assembled; runtime validation required.')
