import test from 'node:test';
import assert from 'node:assert/strict';
import { reconcileBridgeIncidentCommentary as repair } from './reconcile-bridge-incident-commentary.mjs';
function fixture(){
 const frame=(km,ids,detachedCode,entry,incidents=[])=>({raceProgress:{kmFromStart:km},groups:[{displayCode:'F1',physicalLineageId:'L',riderIds:ids},...(detachedCode?[{displayCode:detachedCode,riderIds:['b']}]:[])],riderStates:[{riderId:'a',teamId:'A',displayCode:'F1'},{riderId:'b',teamId:'B',displayCode:detachedCode??'F1'}],commentary:entry?[{eventType:'bridge_progress',physicalLineageId:'L',riderIds:['a','b'],teamIds:['A','B']}]:[],incidents});
 const incident={incidentId:'i',riderIds:['b'],kmFromStart:2,sourceDisplayCode:'F1'};
 return {timeline:{checkpoints:[frame(1,['a','b'],null,false),frame(2,['a'],'I1',false,[incident]),frame(3,['a'],'I1',true),frame(4,['a'],'C1',true)]},incidents:[incident]};
}
test('repair only incident-proven stale roster; track later chase group; idempotent',()=>{let {timeline,incidents}=fixture();const physical=structuredClone(timeline);assert.equal(repair(timeline,incidents),2);assert.equal(repair(timeline,incidents),0);assert.deepEqual(timeline.checkpoints[2].commentary[0].riderIds,['a']);assert.deepEqual(timeline.checkpoints[3].commentary[0].teamIds,['A']);for(let i=0;i<timeline.checkpoints.length;i++){assert.deepEqual(timeline.checkpoints[i].groups,physical.checkpoints[i].groups);assert.deepEqual(timeline.checkpoints[i].riderStates,physical.checkpoints[i].riderStates);assert.deepEqual(timeline.checkpoints[i].incidents,physical.checkpoints[i].incidents);}});
test('reject absent incident ledger',()=>{let {timeline}=fixture();assert.equal(repair(timeline,[]),0);});
test('reject wrong incident source',()=>{let {timeline,incidents}=fixture();incidents[0].sourceDisplayCode='P';assert.equal(repair(timeline,incidents),0);});
test('reject missing active rider in commentary',()=>{let {timeline,incidents}=fixture();timeline.checkpoints[2].commentary[0].riderIds=['b'];timeline.checkpoints[3].commentary[0].riderIds=['b'];assert.equal(repair(timeline,incidents),0);});
