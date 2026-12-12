import {calculateVoteReward,utcWeekStart} from './communityVoteRewards.mjs'
export const PROVIDERS=['Vote4Us','WebGameJp','BrowserGamesTop','Web Game Charts','BrowserMMORPG','Arena Top100','Browser Game Radar']
export const initialSimulation=()=>({wallet:100,carry:0,events:[],pending:{}})
export function startSimulation(s,provider,now){
 if(!PROVIDERS.includes(provider))return s
 const day=new Date(now).toISOString().slice(0,10)
 if(s.events.some(e=>e.provider===provider&&e.day===day))return s
 if(s.pending[provider]&&now<s.pending[provider]+1800000)return s
 return {...s,pending:{...s.pending,[provider]:now}}
}
export function claimSimulation(s,provider,now){
 const started=s.pending[provider],day=new Date(now).toISOString().slice(0,10),week=utcWeekStart(now)
 if(!PROVIDERS.includes(provider)||started===undefined||now-started<30000||now-started>=1800000||s.events.some(e=>e.provider===provider&&e.day===day))return s
 const reward=calculateVoteReward(s.events.filter(e=>e.week===week).length,s.carry)
 const pending={...s.pending};delete pending[provider]
 return {...s,pending,wallet:s.wallet+reward.coins,carry:reward.carryQuarters,events:[...s.events,{provider,day,week,at:now,quarters:reward.quarters,coins:reward.coins}]}
}
