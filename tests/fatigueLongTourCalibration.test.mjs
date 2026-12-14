import test from 'node:test'
import assert from 'node:assert/strict'
import {raceNightRecovery,raceNight,restNight,simulateTour,GRAND_TOUR_23,LONG_TOUR_30,LECO_RECORDED_GAINS} from '../src/lib/server/fatigueLongTourCalibration.mjs'
test('SQL reference points and bounded monotone recovery',()=>{
 assert.deepEqual([10,60,100].map(f=>raceNightRecovery(f,70,65)),[5,12,18])
 for(let r=0;r<=100;r++)for(let f=0;f<=100;f++){
  assert.ok(raceNightRecovery(f,r,65)>=3)
  assert.ok(raceNightRecovery(f,r,65)<=20)
  if(f>0)assert.ok(raceNightRecovery(f,r,65)>=raceNightRecovery(f-1,r,65))
  if(r>0)assert.ok(raceNightRecovery(f,r,65)>=raceNightRecovery(f,r-1,65))
 }
})
test('actual LECO recorded loads retain meaningful fatigue without forcing every protected rider to be tired',()=>{
 const rows=LECO_RECORDED_GAINS.map(r=>simulateTour(r.gains,r,8))
 assert.equal(rows.filter(r=>r.final>0).length,5)
 assert.equal(Math.max(...rows.map(r=>r.final)),10)
})
test('one-day race, three, seven and ten stages carry realistic load',()=>{
 for(const n of [1,3,7,10]){
  const normal=simulateTour(Array.from({length:n},(_,i)=>[9,12,15][i%3]))
  assert.ok(normal.final>0)
  assert.ok(normal.peak<65)
 }
})
test('21 stages over 23 days and 28 stages over 30 days are sustainable',()=>{
 for(const schedule of [GRAND_TOUR_23,LONG_TOUR_30]){
  const normal=simulateTour(schedule)
  const weaker=simulateTour(schedule,{recovery:40,doctor:0})
  assert.ok(normal.peak<60&&normal.final>15)
  assert.ok(weaker.peak<75&&weaker.final>normal.final)
  assert.equal(normal.raceDays,schedule.length-2)
 }
})
test('protected riders conserve while repeatedly aggressive riders accumulate risk',()=>{
 const protectedRider=simulateTour(GRAND_TOUR_23.map(x=>x===null?null:x*0.65),{recovery:80})
 const active=simulateTour(GRAND_TOUR_23)
 const aggressive=simulateTour(GRAND_TOUR_23.map(x=>x===null?null:x+8))
 assert.ok(protectedRider.final<active.final)
 assert.ok(aggressive.final>active.final+30)
 assert.ok(aggressive.peak>=90)
 assert.equal(simulateTour(Array(30).fill(40)).peak,100)
})
test('rest, doctor, activity, travel, fatigue cap and same-input late seed',()=>{
 assert.equal(restNight(40),24)
 assert.equal(restNight(restNight(40)),8)
 assert.equal(raceNight(30,{doctor:2}),raceNight(30,{doctor:1})-1)
 assert.equal(raceNight(30,{activity:3}),raceNight(30)-3)
 assert.equal(raceNight(30,{travel:5}),raceNight(30)+5)
 assert.equal(raceNight(0),0)
 assert.equal(raceNight(100,{travel:99}),100)
 assert.equal(raceNight(17.6),raceNight(Math.round(17.6)))
})

test('30 calendar days with only one rest day or none: ordinary riders remain below severe fatigue',()=>{
 for(const restDays of [[14],[]]){
  const schedule=Array.from({length:30},(_,i)=>restDays.includes(i)?null:[10,9,15,12,16][i%5])
  const normal=simulateTour(schedule)
  const weaker=simulateTour(schedule,{recovery:40,doctor:0})
  assert.ok(normal.peak<65)
  assert.ok(weaker.peak<80)
 }
})
