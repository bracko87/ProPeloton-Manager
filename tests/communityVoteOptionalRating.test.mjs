import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
const read = p => readFileSync(new URL('../'+p,import.meta.url),'utf8')
const sql=read('docs/community-vote-optional-rating.sql')
const edge=read('supabase/functions/community-vote-claim/index.ts')
const ui=read('src/components/layout/CommunityVoteButton.tsx')
test('optional confirmations cannot settle rewards and have server-owned identity, time and limits',()=>{
  assert.match(sql,/current_user<>'service_role'/)
  assert.match(sql,/token=p_token and user_id=p_user and provider='onlinesportmanagers'/)
  assert.match(sql,/i\.created_at\+interval '30 seconds'/)
  assert.match(sql,/last_rating\+interval '120 hours'/)
  assert.match(sql,/ENABLE ROW LEVEL SECURITY/i)
  assert.doesNotMatch(sql,/apply_coin_delta|community_vote_events|community_vote_balances|premium_entitlements/)
  const branch=edge.split("if(body.provider==='onlinesportmanagers'){")[1].split('if(!providers.has')[0]
  assert.match(branch,/p_user:user.id/)
  assert.match(branch,/confirmed===true/)
  assert.match(branch,/return reply\(200,optional.data\)/)
  assert.doesNotMatch(branch,/apply_verified_community_vote_v1/)
})
test('server restores optional and regular pending confirmations and UI shows completion',()=>{
  assert.match(edge,/optionalRating:optional.data,pendingIntents/)
  assert.match(edge,/completedProviders.has\(i.provider\)/)
  assert.match(ui,/setIntents\(pending\);setRemote\(data\)/)
  assert.match(ui,/onClick=\{\(\)=>void startOptional\(url\)\}/)
  assert.match(ui,/onClick=\{\(\)=>void confirmOptional\(\)\}/)
  assert.match(ui,/optionalDone\?<span role="status"/)
  assert.match(ui,/remote\.completed.length\} \/ 6/)
  assert.doesNotMatch(ui,/ready\?selfConfirmation\[lang\]/)
})
