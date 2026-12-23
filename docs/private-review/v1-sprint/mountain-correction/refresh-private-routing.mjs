import {cpSync,existsSync,readFileSync,writeFileSync} from 'node:fs'
import {resolve,join,dirname,sep} from 'node:path'
import {fileURLToPath} from 'node:url'
import {createHash} from 'node:crypto'
const [source,destination]=process.argv.slice(2)
if(!source||!destination)throw Error('Source and destination required')
const src=resolve(source),dest=resolve(destination),here=dirname(fileURLToPath(import.meta.url))
if(existsSync(dest)||dest.startsWith(src+sep))throw Error('Destination must be new and outside source')
const workers=['safe-resume','pass1-resume','pass2-resume','runner'].map(n=>'universal-race-stage-'+n)
for(const w of workers)if(!existsSync(join(src,w,'revision-routing.mjs')))throw Error('Missing routing module: '+w)
cpSync(src,dest,{recursive:true,errorOnExist:true,force:false})
const routing=readFileSync(join(here,'revision-routing.mjs'))
for(const w of workers)writeFileSync(join(dest,w,'revision-routing.mjs'),routing)
writeFileSync(join(dest,'PRIVATE-NOT-FOR-DEPLOYMENT.txt'),'Private runtime test package. No deployment authorized.\nRouting SHA256: '+createHash('sha256').update(routing).digest('hex')+'\n')
console.log('Updated routing in four isolated workers; source preserved.')
