import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { resolve } from 'node:path'
import { strict as assert } from 'node:assert'
import {correctedRevision} from '../../supabase/functions/_shared/version-i/candidate-revision.mjs'
const read=p=>readFileSync(p,'utf8').replaceAll('\r','')
const docs=resolve(import.meta.dirname,'../../docs/version-i')
const archived=read(resolve(process.env.VERSION_I_TEST_DEPS||resolve(import.meta.dirname,'../../../deps'),'claim-reference.txt')).split('AS $function$')[1].split('$function$')[0]
// Production adds these ownership and quarantine checks to the archived function.
const marker='    and (s.lease_expires_at is null'
const original=archived.replace(marker,`    -- Do not consume a retry for an invalid parent run or stale owner.
    and not exists (select from public.race_stage_calculation_quarantine_v1 q where q.stage_id=s.stage_id)
    and exists (
      select 1 from public.race_stage_simulation_runs r
      join public.race_stage_automation_state a on a.stage_id=r.stage_id and a.simulation_run_id=r.id
      where r.id=s.simulation_run_id and r.stage_id=s.stage_id
        and r.status='running' and r.result_summary_json->>'calculation_contract'='phase11b_claim_pending_v1'
    )
`+marker)
const hash=s=>createHash('md5').update(s).digest('hex')
function patch(src,file){
 const sql=read(resolve(docs,file))
 const [before,after]=[...sql.matchAll(/constant text := '([a-f0-9]{32})'/g)].map(x=>x[1])
 const [from,to]=sql.split('$match$').filter((_,i)=>i%2)
 const edits=[...sql.matchAll(/replace\(definition,\$old\$([\s\S]*?)\$old\$,\$new\$([\s\S]*?)\$new\$\)/g)]
 assert.equal(edits.length,5)
 const bounded=source=>{
  const digests=[...sql.split('DO $bounded$')[1].matchAll(/IS DISTINCT FROM '([a-f0-9]{32})'/g)].map(m=>m[1])
  assert.equal(hash(source),digests[0])
  for(const [,needle,replacement] of edits){
   assert.equal(source.split(needle).length,2)
   source=source.replace(needle,()=>replacement)
  }
  assert.equal(hash(source),digests[1])
  return source
 }
 const reverse=file.startsWith('03')
 if(reverse)src=bounded(src)
 assert.equal(hash(src),before)
 assert.equal(src.split(from).length,2)
 let next=src.replace(from,to)
 assert.equal(hash(next),after)
 if(!reverse)next=bounded(next)
 return next
}
const updated=patch(original,'02-recovery-dispatch.sql')
assert.ok(updated.includes(correctedRevision))
assert.ok(updated.includes("survival_phase'='safe_mode_step_7_complete'"))
assert.ok(read(resolve(docs,'future-cutoff-guard.sql')).includes(hash(updated)))
assert.equal(patch(updated,'03-rollback-dispatch.sql'),original)
assert.throws(()=>patch(original+' -- drift','02-recovery-dispatch.sql'))
assert.throws(()=>patch(updated,'02-recovery-dispatch.sql'))
console.log('PASS SQL claim text patch, exact reversal, drift and repeat rejection. Static test only.')
