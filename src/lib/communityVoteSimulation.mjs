// Local simulation only. Never writes to a real wallet or Premium entitlement.
export const PROVIDERS=['Vote4Us','WebGameJp','BrowserGamesTop','BrowserMMORPG','Arena Top100','Browser Game Radar','OnlineSportManagers']
const DAY=86400000
const date=t=>new Date(t).toISOString().slice(0,10)
const previous=t=>date(t-DAY)
export const initialSimulation=()=>({wallet:100,events:[],pending:{},accepted:false,cycle:0,streak:0,pendingCoins:0,monthlyPaid:0,lastCompleted:null,limitedPremiumDays:0,history:[]})
export function reconcileSimulation(s,now){
 if(!s.lastCompleted||s.lastCompleted>=previous(now))return s
 return {...s,cycle:0,streak:0,pendingCoins:0,monthlyPaid:0,lastCompleted:null,pending:{},history:[...s.history,{day:date(now),message:'Challenge interrupted; pending rewards cancelled.'}]}
}
export function startSimulation(state,provider,now){
 const s=reconcileSimulation(state,now)
 if(!s.accepted||!PROVIDERS.includes(provider))return s
 if(s.events.some(e=>e.provider===provider&&e.day===date(now)))return s
 if(s.pending[provider]!==undefined&&now<s.pending[provider]+1800000)return s
 return {...s,pending:{...s.pending,[provider]:now}}
}
export function claimSimulation(state,provider,now){
 const s=reconcileSimulation(state,now),started=s.pending[provider],day=date(now)
 if(!s.accepted||!PROVIDERS.includes(provider)||started===undefined||now-started<30000||now-started>=1800000||date(started)!==day||s.events.some(e=>e.provider===provider&&e.day===day))return s
 const pending={...s.pending};delete pending[provider]
 const events=[...s.events,{provider,day,at:now,method:'self_confirmed_test'}]
 let next={...s,pending,events}
 if(s.lastCompleted===day||!PROVIDERS.every(p=>events.some(e=>e.day===day&&e.provider===p)))return next
 const cycle=s.cycle+1,streak=s.streak+1
 const milestone=cycle===2||cycle===4?3:cycle===7?4:0
 let held=s.pendingCoins+milestone,paid=0,premium=0
 if(cycle===7){paid=held;held=0}
 // Day 30 settles the partial two-day cycle plus the two-Coin completion bonus.
 if(streak===30){paid=45-s.monthlyPaid;held=0;premium=10}
 const message=streak===30?'30-day challenge completed: 45 total Coins and 10 limited Premium days.':cycle===7?'Seven-day challenge completed: 10 Coins secured.':milestone?milestone+' pending Coins earned.':'Daily challenge completed.'
 return {...next,lastCompleted:day,cycle:streak===30||cycle===7?0:cycle,streak:streak===30?0:streak,pendingCoins:held,wallet:s.wallet+paid,monthlyPaid:streak===30?0:s.monthlyPaid+paid,limitedPremiumDays:s.limitedPremiumDays+premium,history:[...s.history,{day,message}]}
}
