import test from 'node:test';
import assert from 'node:assert/strict';
import {raceCategoryBadgeClass, participationStageMap, confirmedParticipation, PARTICIPATION_STATUSES} from './raceParticipation.js';
test('each current race category is distinct, case agnostic, and unknown category is neutral', () => {
 const names=['1.1','1.2','1.HC','1.Pro','1.UWT','2.1','2.2','2.HC','2.Pro','2.UWT','WRC','National Association','NC'];
 assert.equal(new Set(names.map(raceCategoryBadgeClass)).size,names.length);
 assert.equal(raceCategoryBadgeClass('2.PRO'),raceCategoryBadgeClass('2.Pro'));
 assert.equal(raceCategoryBadgeClass('unknown'),'bg-slate-100 text-slate-700');
});
test('only current-month recorded stages, excluding future and cancelled stages',()=>{
 const races=[{id:'one'},{id:'two'}];
 const stages={one:[{id:'1',stage_date:'2000-02-14'},{id:'2',stage_date:'2000-02-16'},{id:'3',stage_date:'2000-02-14',weather_cancelled:true}],two:[{id:'4',stage_date:'2000-02-15T12:00:00'}],other:[{id:'5',stage_date:'2000-02-13'}]};
 assert.deepEqual([...participationStageMap(races,stages,'2000-02-15')],[['1','one'],['4','two']]);
 assert.equal(participationStageMap(races,stages,null).size,0);
});
test('actual result including DNF, DSQ and OTL counts; DNS, wrong stage or race never counts',async()=>{
 const stageMap=new Map([['1','one'],['2','two'],['3','three'],['4','four'],['5','five'],['6','six']]);
 const rows=[
  {stage_id:'1',race_id:'one',status:'finished'},
  {stage_id:'1',race_id:'one',status:'finished'},
  {stage_id:'2',race_id:'two',status:'dnf'},
  {stage_id:'3',race_id:'three',status:'dsq'},
  {stage_id:'4',race_id:'four',status:'otl'},
  {stage_id:'5',race_id:'five',status:'dns'},
  {stage_id:'6',race_id:'wrong',status:'finished'},
  {stage_id:'unknown',race_id:'six',status:'finished'}
 ];
 assert.deepEqual([...await confirmedParticipation(stageMap,async ids=>{assert.equal(ids.length,6);return rows})],['one','two','three','four']);
 assert.ok(!PARTICIPATION_STATUSES.includes('dns'));
});
test('deduplicates across stages, batches sequentially, empty months cause no request',async()=>{
 const map=new Map(Array.from({length:61},(_,i)=>[String(i),'race']));
 const counts=[];
 let active=0;
 const races=await confirmedParticipation(map,async ids=>{assert.equal(active++,0);counts.push(ids.length);await Promise.resolve();active--;return ids.map(stage_id=>({stage_id,race_id:'race',status:'finished'}))});
 assert.deepEqual(counts,[24,24,13]);assert.deepEqual([...races],['race']);
 const empty=await confirmedParticipation(new Map(),()=>{throw Error('unexpected request')});assert.equal(empty.size,0);
});
test('aborted batch and data failures do not look like empty participation',async()=>{
 const ac=new AbortController();ac.abort();
 await assert.rejects(confirmedParticipation(new Map([['1','one']]),()=>[],ac.signal),/aborted/);
 await assert.rejects(confirmedParticipation(new Map([['1','one']]),()=>{throw Error('network')}),/network/);
});
