// FBT-001: offline mirror of the proposed SQL race-night curve.
// No production calls, random health events or race physics changes.
export const clampFatigue = n => Math.max(0, Math.min(100, Math.round(n)))
const bound = n => Math.max(0, Math.min(100, n))
export function baseRecovery(recovery=50,morale=50) {
 return Math.max(3, Math.round(4+bound(recovery)*0.07+(morale>=80?1:morale<40?-1:0)))
}
export function raceNightRecovery(fatigue,recovery=50,morale=50) {
 return Math.max(3, Math.round(baseRecovery(recovery,morale)*0.45+bound(fatigue)*0.14))
}
// Post-stage fatigue is already persisted once; do not add activity load again.
export function raceNight(post,{recovery=70,morale=65,doctor=1,activity=0,travel=0,campus=false}={}) {
 const stored=clampFatigue(post)
 const points=raceNightRecovery(stored,recovery,morale)+doctor+activity
 return clampFatigue(Math.max(0,stored-(campus?Math.round(points*1.05):points))+Math.max(0,travel))
}
// Existing non-race recovery, age and morale adjustments unchanged.
export function restNight(fatigue,{recovery=70,morale=65,doctor=1,age=25,activity=0,travel=0,campus=false}={}) {
 const base=Math.max(3,Math.round(8+bound(recovery)*0.1+(morale>=80?1:morale<40?-1:0)-(age>=31?1:0)))
 const points=base+doctor+activity
 return clampFatigue(Math.max(0,clampFatigue(fatigue)-(campus?Math.round(points*1.05):points))+Math.max(0,travel))
}
export function simulateTour(gains,profile={},initial=0) {
 let fatigue=clampFatigue(initial)
 const days=gains.map((gain,i)=>{
  const before=fatigue
  const post=gain===null?before:clampFatigue(before+gain)
  fatigue=gain===null?restNight(post,profile):raceNight(post,profile)
  return {day:i+1,before,post,fatigue,rest:gain===null}
 })
 return {days,final:fatigue,peak:Math.max(initial,...days.map(x=>x.post)),raceDays:days.filter(x=>!x.rest).length}
}
export const GRAND_TOUR_23=[9,10,15,10,12,16,10,null,9,15,10,16,10,9,16,null,10,9,15,16,10,9,15]
export const LONG_TOUR_30=Array.from({length:30},(_,i)=>[9,19].includes(i)?null:[10,9,15,12,16][i%5])
export const LECO_RECORDED_GAINS=[
 {name:'Ognjen Mihajlovic',recovery:81,morale:68,gains:[1.818676,7.86318,3.323873]},
 {name:'Marko Pavlovic',recovery:76,morale:70,gains:[2.702716,11.046651,4.831885]},
 {name:'Luka Djordjevic',recovery:76,morale:71,gains:[2.74866,9.633017,4.583885]},
 {name:'Stefan Mihajlovic',recovery:72,morale:62,gains:[1.498926,7.478957,2.471816]},
 {name:'Ognjen Jovanovic',recovery:80,morale:61,gains:[2.968737,11.175414,5.04892]},
 {name:'Ognjen Kostic',recovery:68,morale:56,gains:[4.545001,12.684717,6.039161]}
]
