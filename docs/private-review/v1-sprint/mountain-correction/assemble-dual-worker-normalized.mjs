import {readFileSync,writeFileSync,mkdirSync,cpSync,existsSync} from 'node:fs'
import {resolve,join,dirname} from 'node:path'
import {createHash} from 'node:crypto'
const [source,dest,worker,adapter,revision]=process.argv.slice(2)
if(!source||!dest||!worker||!adapter||!revision||revision==='3668d217266411773650bb36b0411d6e082e0520')throw Error('Usage: package sourceDir destinationDir integratedWorker adapter')
const src=resolve(source),out=resolve(dest)
if(existsSync(out)||out.startsWith(src+'/')||out.startsWith(src+'\\'))throw Error('Destination must be new and outside source')
const originalBytes=readFileSync(join(src,'line.ts'),'utf8')
const original=originalBytes.replace(/\r\n/g,'\n')
const hash=s=>createHash('sha256').update(s).digest('hex')
const expected=process.env.VERSION_I_EXPECTED_CORE_SHA256||'413dab4db12944cbf917367c05cead906763fa36942c94efdfcdfc6ca25150d0'
if(hash(original)!==expected)throw Error('Unexpected normalized original core hash: '+hash(original))
const marker='    return [...riderIds].sort()\n  }\n\n  const mergeFrontGroupsIntoPeloton'
if(original.split(marker).length!==2)throw Error('Unexpected lineage source')
const patched=original.replace(marker,`    return [...riderIds].filter(id => !phase4.riderStates.some(row =>
      row.riderId === id && row.contactLossKm !== null &&
      row.contactLossGapPenaltySeconds > 0 &&
      row.contactLossKm <= kmFromStart + 0.000001 &&
      (row.contactLossRejoinKm == null || row.contactLossRejoinKm > kmFromStart + 0.000001)
    )).sort()
  }

  const mergeFrontGroupsIntoPeloton`)
const index=readFileSync(worker,'utf8'),mod=readFileSync(adapter,'utf8')
if(!index.includes('prepareVersionIMountainInput(input, built.climbs)')||!mod.includes('export function prepareVersionIMountainInput'))throw Error('Wrong integration inputs')
cpSync(src,out,{recursive:true,errorOnExist:true,force:false})
writeFileSync(join(out,'line.original.ts'),originalBytes)
writeFileSync(join(out,'line.ts'),patched)
for(const name of ['revision-routing.mjs','worker-route-adapter.mjs'])cpSync(join(dirname(worker),name),join(out,name))
cpSync(join(dirname(worker),'release-route.dual.ts'),join(out,'release-route.ts'))
writeFileSync(join(out,'candidate-revision.mjs'),'export const correctedRevision='+JSON.stringify(revision)+'\n')
writeFileSync(join(out,'index.ts'),index)
writeFileSync(join(out,'prepare-version-i-mountain.mjs'),mod)
const manifest={revision,deployable:false,reason:'Revision routing and checkpoint compatibility not validated',originalCore:hash(originalBytes),normalizedOriginalCore:hash(original),correctedCore:hash(patched),worker:hash(index),adapter:hash(mod)}
writeFileSync(join(out,'private-candidate-manifest.json'),JSON.stringify(manifest,null,2))
console.log(JSON.stringify(manifest,null,2))
