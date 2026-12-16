import test from 'node:test';
import assert from 'node:assert/strict';
import { getRaceRegistrationPolicy, shortlistCapacity, partitionPreliminaryCandidates, transitionRegistrationPolicy } from '../src/lib/raceRegistrationPolicyV2.mjs';

test("early Jan 15", () => assert.equal((()=>{const p=getRaceRegistrationPolicy("2000-01-15T12:00:00Z");return p.opens==="2000-01-01"&&p.finalTeamList==="2000-01-14"&&p.preliminary===null&&p.lock==="2000-01-15T09:00:00.000Z"})(), true));
test("Jan 16 no impossible preliminary", () => assert.equal((()=>{const p=getRaceRegistrationPolicy("2000-01-16T12:30:00Z");return p.opens==="2000-01-01"&&p.finalTeamList==="2000-01-02"&&p.preliminary===null&&p.lock==="2000-01-15T12:30:00.000Z"})(), true));
test("Jan 22 preliminary would coincide with opening", () => assert.equal((()=>getRaceRegistrationPolicy("2000-01-22T13:00:00Z").preliminary===null)(), true));
test("Jan 31 timeline", () => assert.equal((()=>{const p=getRaceRegistrationPolicy("2000-01-31T16:00:00Z");return p.opens==="2000-01-01"&&p.preliminary==="2000-01-10"&&p.finalTeamList==="2000-01-17"&&p.lock==="2000-01-30T16:00:00.000Z"})(), true));
test("Feb 1 timeline", () => assert.equal((()=>{const p=getRaceRegistrationPolicy("2000-02-01T14:00:00Z");return p.opens==="2000-01-02"&&p.preliminary==="2000-01-11"&&p.finalTeamList==="2000-01-18"&&p.lock==="2000-01-31T14:00:00.000Z"})(), true));
test("standard timeline", () => assert.equal((()=>{const p=getRaceRegistrationPolicy("2000-03-20T09:15:00Z");return p.opens==="2000-02-19"&&p.preliminary==="2000-02-28"&&p.finalTeamList==="2000-03-06"&&p.lock==="2000-03-19T09:15:00.000Z"})(), true));
test("next season exception", () => assert.equal((()=>getRaceRegistrationPolicy("2001-01-15T12:00:00Z").lock==="2001-01-15T09:00:00.000Z")(), true));
test("12 capacity retains 13", () => assert.equal((()=>shortlistCapacity(12)===13)(), true));
test("20 capacity retains 22", () => assert.equal((()=>shortlistCapacity(20)===22)(), true));
test("small field uses strict cap", () => assert.equal((()=>shortlistCapacity(4)===4)(), true));
test("20 applicants: 13 retained, seven rejected", () => assert.equal((()=>{const ids=Array.from({length:20},(_,i)=>String(i+1));const p=partitionPreliminaryCandidates(ids,12);return p.retained.length===13&&p.rejected.length===7&&p.retained[12]==="13"&&p.rejected[0]==="14"})(), true));
test("under capacity no rejection", () => assert.equal((()=>partitionPreliminaryCandidates(["a","b"],12).rejected.length===0)(), true));
test("already accepted slots respected", () => assert.equal((()=>partitionPreliminaryCandidates(Array.from({length:20},(_,i)=>String(i)),12,2).retained.length===11)(), true));
test("expired final cutoff grandfathered", () => assert.equal((()=>{const p=transitionRegistrationPolicy(getRaceRegistrationPolicy("2000-01-25T14:00:00Z"),{gameDay:"2000-01-11",applicationStatus:"open",oldOpen:"2000-01-01",oldClose:"2000-01-22"});return p.applicationCloses==="2000-01-22"&&p.preliminary===null&&!p.changeApplicationWindow})(), true));
test("elapsed preliminary skipped", () => assert.equal((()=>{const p=transitionRegistrationPolicy(getRaceRegistrationPolicy("2000-01-31T14:00:00Z"),{gameDay:"2000-01-11",applicationStatus:"open",oldOpen:"2000-01-01",oldClose:"2000-01-28"});return p.preliminary===null&&p.applicationCloses==="2000-01-17"})(), true));
test("closed window unchanged", () => assert.equal((()=>{const p=transitionRegistrationPolicy(getRaceRegistrationPolicy("2000-02-10T14:00:00Z"),{gameDay:"2000-01-11",applicationStatus:"closed",oldOpen:"2000-01-01",oldClose:"2000-02-03"});return !p.changeApplicationWindow&&p.applicationCloses==="2000-02-03"})(), true));
test("open window remains open and upcoming preliminary scheduled", () => assert.equal((()=>{const p=transitionRegistrationPolicy(getRaceRegistrationPolicy("2000-02-15T14:00:00Z"),{gameDay:"2000-01-11",applicationStatus:"open",oldOpen:"2000-01-01",oldClose:"2000-02-08"});return p.opens==="2000-01-01"&&p.preliminary==="2000-01-25"&&p.applicationCloses==="2000-02-01"})(), true));
test("existing final decisions preserved", () => assert.equal((()=>!transitionRegistrationPolicy(getRaceRegistrationPolicy("2000-02-15T14:00:00Z"),{gameDay:"2000-01-11",applicationStatus:"open",oldOpen:"2000-01-01",oldClose:"2000-02-08",hasFinalDecisions:true}).changeApplicationWindow)(), true));
test("exact lock second", () => assert.equal((()=>{const t=Date.parse(getRaceRegistrationPolicy("2000-03-20T09:15:00Z").lock);return t-1000<t&&!(t<t)})(), true));
test("invalid date rejected", () => assert.equal((()=>{try{getRaceRegistrationPolicy("2000-02-31T12:00:00Z");return false}catch{return true}})(), true));
test("duplicate candidates rejected", () => assert.equal((()=>{try{partitionPreliminaryCandidates(["a","a"],12);return false}catch{return true}})(), true));

for (const [race, start, lock] of [
  ['Andratx', '2000-02-01T13:15:00Z', '2000-01-31T13:15:00.000Z'],
  ['Alpes-Méditerranée', '2000-02-22T13:30:00Z', '2000-02-21T13:30:00.000Z'],
  ['Alternative 11:30 start', '2000-02-22T11:30:00Z', '2000-02-21T11:30:00.000Z'],
]) {
  test(race + ' lineup deadline ' + lock, () => {
    assert.equal(getRaceRegistrationPolicy(start).lock, lock);
  });
}

test("Provence target 16 keeps up to 17",()=>assert.equal(shortlistCapacity(16),17));

import { previewRegistrationSchedule } from '../src/lib/raceRegistrationPolicyV2.mjs';
test('Provence preview separates lineup from all three tactical locks',()=>{
  const stages=[[13,15],[13,30],[11,30]].map(([h,m],i)=>({stage_number:i+1,stage_date:'2000-02-'+(14+i),planned_start_hour_number:h,planned_start_minute:m}));
  const p=previewRegistrationSchedule(stages,'2000-01-14',true,'2000-01-01');
  assert.equal(p.timeline.application_open_game_at,'2000-01-01T00:00:00');
  assert.equal(p.timeline.preliminary_game_at,'2000-01-24T00:00:00');
  assert.equal(p.timeline.final_team_list_game_at,'2000-01-31T00:00:00');
  assert.equal(p.timeline.rider_lock_game_at,'2000-02-13T13:15:00.000Z');
  assert.deepEqual(p.tactics.map(t=>t.lock.slice(5,16)),['02-14T10:15','02-15T10:30','02-16T08:30']);
  assert.equal(previewRegistrationSchedule(stages,'2000-01-29',true),null);
});
