import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const sql=fs.readFileSync(new URL('./permanent-bounded-submit-where-safety-hotfix.sql',import.meta.url),'utf8');
test('large submission singleton temp updates all have a row predicate',()=>{
  assert.match(sql,/singleton boolean primary key default true check\(singleton\)/i);
  const updates=[...sql.matchAll(/update pg_temp\.ppm_large_submit_state_v1\b[\s\S]*?;/gi)].map(x=>x[0]);
  assert.equal(updates.length,5);
  for(const statement of updates)assert.match(statement,/where singleton=true;$/i);
});
test('deterministic update/delete safety failures are classified instead of transport retries',()=>{
  assert.match(sql,/if p_error ~ '\^universal_race_stage_submit_chunked_\(calculation\|with_receipt\)_v1:' and p_error ~\* '\(UPDATE\|DELETE\) requires a WHERE clause' then\s+v_reason:='safe_step10_submission_sql_safety_error'/);
  assert.match(sql,/if v_reason is not null and v_contract='phase11b_claim_pending_v1'/);
  assert.match(sql,/checkpoint_preserved',true,'transfer_chunks_preserved',true/);
});
