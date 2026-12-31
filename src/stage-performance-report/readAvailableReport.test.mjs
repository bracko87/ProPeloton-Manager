import test from 'node:test';
import assert from 'node:assert/strict';
import {readAvailableReport} from './readAvailableReport.mjs';
const input={identity:{userId:'u'},teamId:'t',raceId:'r',stageId:'s'};
test('reader binds identity and enforces expiry and participation predicates',async()=>{
 const report={teamId:'t'};
 assert.deepEqual(await readAvailableReport({...input,query:async(sql,p)=>{
 assert.deepEqual(p,['t','r','s',1,'u']);
 for(const pattern of [/owner_user_id=\$5/,/is_anonymous is false/,/expires_game_at > public\._get_current_game_clock_ts/,/s\.team_id=r\.team_id/,/simulation_run_id is distinct from/])assert.match(sql,pattern);
 return {rows:[{report_data:report}]};
 }}),report);
});
test('missing or ambiguous report fails closed',async()=>{for(const rows of [[],[{report_data:{}},{report_data:{}}]])assert.equal(await readAvailableReport({...input,query:async()=>({rows})}),null);});
test('missing identity prevents database access',async()=>assert.rejects(readAvailableReport({...input,identity:null,query:()=>assert.fail()}),/authorization_required/));
