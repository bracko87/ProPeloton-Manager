import {readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs'
import {join,resolve,dirname,basename} from 'node:path'
import {fileURLToPath} from 'node:url'
import {createHash} from 'node:crypto'
const here=dirname(fileURLToPath(import.meta.url))
const out=resolve(process.argv[2]||'production-baseline-extracted')
if(existsSync(out))throw Error('Destination must be new')
const baseline=JSON.parse(readFileSync(join(here,'production-baseline.json'),'utf8'))
const hash=s=>createHash('sha256').update(s).digest('hex')
const manifest=[]
for(const w of baseline.workers){
 const a=JSON.parse(readFileSync(join(here,'rollback',w.slug+'.json'),'utf8'))
 if(a.slug!==w.slug||a.version!==w.version||a.source_sha256!==w.source_sha256)throw Error('Archive metadata mismatch '+w.slug)
 if(a.files.length!==w.files.length)throw Error('File count mismatch')
 for(const f of a.files){
  const expected=w.files.find(e=>e.name===f.name)
  if(!expected||expected.characters!==f.content.length||f.name!==w.slug+'/'+basename(f.name))throw Error('Unexpected archive file '+f.name)
  manifest.push({name:f.name,sha256:hash(f.content),normalizedSha256:hash(f.content.replace(/\r\n/g,'\n'))})
 }
}
mkdirSync(out,{recursive:true})
for(const w of baseline.workers){
 const a=JSON.parse(readFileSync(join(here,'rollback',w.slug+'.json'),'utf8'))
 mkdirSync(join(out,w.slug))
 for(const f of a.files)writeFileSync(join(out,f.name),f.content,{flag:'wx'})
}
writeFileSync(join(out,'source-fingerprints.json'),JSON.stringify(manifest,null,2))
console.log(JSON.stringify(manifest,null,2))
