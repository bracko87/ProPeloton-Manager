// Tutorial-only fixture. No imports from the game client, database, race engine or wallet.
export const PRACTICE_VERSION = 1
export const MIN_RIDERS = 6
export const MAX_RIDERS = 6
export const RIDERS = Object.freeze([
  { id: 'p1', name: 'Alex Morgan', role: 'Sprinter', condition: 'Fresh', eligible: true },
  { id: 'p2', name: 'Luca Martin', role: 'Lead-out', condition: 'Fresh', eligible: true },
  { id: 'p3', name: 'Sam Novak', role: 'Flat specialist', condition: 'Fresh', eligible: true },
  { id: 'p4', name: 'Noah Silva', role: 'Climber', condition: 'Fresh', eligible: true },
  { id: 'p5', name: 'Elias Rossi', role: 'All-rounder', condition: 'Fresh', eligible: true },
  { id: 'p6', name: 'Mika Costa', role: 'Domestique', condition: 'Fresh', eligible: true },
  { id: 'p7', name: 'Theo Meyer', role: 'Time trialist', condition: 'Available', eligible: true },
  { id: 'p8', name: 'Jonas Lee', role: 'Climber', condition: 'Overlapping race', eligible: false },
])
export const STAGES = Object.freeze([{ name:'Stage 1 — Flat, 120 km', terrain:'Flat' },{name:'Stage 2 — Hilly, 140 km',terrain:'Hilly'}])
export const STAFF = Object.freeze(['Sport Director','Team Doctor','Mechanic'])
export const ASSETS = Object.freeze(['Team bus','Equipment van','Team car'])
export const EQUIPMENT = Object.freeze(['Balanced road setup','Sprint / flat setup','Climbing setup'])
export const TACTICS = Object.freeze(['Support sprinter','Protect GC leader','Breakaway opportunity'])
export const ROLES = Object.freeze(['Leader','Sprinter','Lead-out','Domestique','Climber','Free role'])
export const COMMANDS = Object.freeze(['Conserve energy','Protect leader','Set tempo','Follow attacks','Sprint finish'])
const uniq = a => [...new Set(a)]
export function addGameDays(day,n) {
  if(typeof day!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(day)) throw Error('Invalid game date')
  const d = new Date(day+'T00:00:00Z')
  if(!Number.isFinite(d.getTime())||d.toISOString().slice(0,10)!==day) throw Error('Invalid game date')
  d.setUTCDate(d.getUTCDate()+n)
  return d.toISOString().slice(0,10)
}
export function practiceTimeline(gameDay) {
  // A deliberately ordinary example, avoiding the early-January special rule.
  let start=addGameDays(gameDay,5)
  if(start.slice(5,7)==='01'&&Number(start.slice(8,10))<=15) start=start.slice(0,4)+'-01-16'
  const open=addGameDays(start,-30), seasonStart=start.slice(0,4)+'-01-01'
  const opens=open<seasonStart?seasonStart:open
  const preliminary=addGameDays(start,-21), final=addGameDays(start,-14)
  return {gameDay,start,opens,preliminary:preliminary>opens?preliminary:null,final:final<seasonStart?seasonStart:final,lock:addGameDays(start,-1)+' 14:00',startAt:start+' 14:00'}
}
function defaultStage(index) {return {equipment:index===0?EQUIPMENT[1]:EQUIPMENT[0],tactic:index===0?TACTICS[0]:TACTICS[1],bidons:2,gels:2,nutrition:1,roles:{},commands:{},saved:false}}
export function createPractice(gameDay) {
  return {version:PRACTICE_VERSION,timeline:practiceTimeline(gameDay),step:'apply',riders:[],staff:[],assets:[],equipment:EQUIPMENT[0],raceSaved:false,stages:[defaultStage(0),defaultStage(1)],stock:{bidons:12,gels:12,nutrition:6},mode:'manual',fallback:false,locked:false,complete:false}
}
export function validLineup(ids) {return Array.isArray(ids)&&ids.length>=MIN_RIDERS&&ids.length<=MAX_RIDERS&&uniq(ids).length===ids.length&&ids.every(id=>RIDERS.some(r=>r.id===id&&r.eligible))}
export function fallbackLineup(ids) {
  const valid=uniq(ids.filter(id=>RIDERS.some(r=>r.id===id&&r.eligible))).slice(0,MAX_RIDERS)
  return [...valid,...RIDERS.filter(r=>r.eligible&&!valid.includes(r.id)).map(r=>r.id)].slice(0,MIN_RIDERS)
}
export function stockRequired(stages,riders) {
  return stages.reduce((a,s)=>({bidons:a.bidons+s.bidons*riders,gels:a.gels+s.gels*riders,nutrition:a.nutrition+s.nutrition*riders}),{bidons:0,gels:0,nutrition:0})
}
export function stockShortage(s) {const need=stockRequired(s.stages,s.riders.length||MIN_RIDERS);return Object.fromEntries(Object.keys(need).map(k=>[k,Math.max(0,need[k]-s.stock[k])]))}
function enoughStock(s) {return Object.values(stockShortage(s)).every(n=>n===0)}
function stageValid(stage,riders) {
  return EQUIPMENT.includes(stage.equipment)&&TACTICS.includes(stage.tactic)&&Number.isInteger(stage.bidons)&&stage.bidons>=1&&stage.bidons<=10&&Number.isInteger(stage.gels)&&stage.gels>=0&&stage.gels<=4&&Number.isInteger(stage.nutrition)&&stage.nutrition>=0&&stage.nutrition<=2&&riders.every(id=>ROLES.includes(stage.roles[id])&&COMMANDS.includes(stage.commands[id]))
}
function autoStage(s,index) {
  const stage=defaultStage(index)
  s.riders.forEach((id,i)=>{stage.roles[id]=i===0?(index===0?'Sprinter':'Leader'):i===1?'Lead-out':'Domestique';stage.commands[id]=i===0?(index===0?'Sprint finish':'Conserve energy'):'Protect leader'})
  return stage
}
function requireStep(s,steps) {if(!steps.includes(s.step)||s.locked)throw Error('This action is not available at the current practice step.')}
export function practiceReducer(s,a) {
  switch(a.type) {
    case 'apply': requireStep(s,['apply']);return {...s,step:'accepted'}
    case 'prepare': requireStep(s,['accepted']);return {...s,step:'riders'}
    case 'toggleRider': {
      requireStep(s,['riders'])
      if(!RIDERS.some(r=>r.id===a.id&&r.eligible))throw Error('That rider is unavailable.')
      const riders=s.riders.includes(a.id)?s.riders.filter(x=>x!==a.id):[...s.riders,a.id]
      if(riders.length>MAX_RIDERS)throw Error('This practice race allows six riders.')
      return {...s,riders}
    }
    case 'confirmRiders': requireStep(s,['riders']);if(!validLineup(s.riders))throw Error('Select exactly six eligible riders.');return {...s,step:'resources'}
    case 'toggleStaff':
    case 'toggleAsset': {
      requireStep(s,['resources']);const key=a.type==='toggleStaff'?'staff':'assets',allowed=key==='staff'?STAFF:ASSETS
      if(!allowed.includes(a.id))throw Error('Unknown practice resource.')
      return {...s,[key]:s[key].includes(a.id)?s[key].filter(x=>x!==a.id):[...s[key],a.id]}
    }
    case 'equipment': requireStep(s,['resources']);if(!EQUIPMENT.includes(a.value))throw Error('Invalid setup.');return {...s,equipment:a.value}
    case 'submitRace': requireStep(s,['resources']);if(!validLineup(s.riders)||!s.staff.includes('Sport Director')||!s.assets.includes('Team car'))throw Error('For this exercise select six riders, the practice Sport Director and a team car.');return {...s,raceSaved:true,step:'stages'}
    case 'editRiders': requireStep(s,['resources','stages','review']);return {...s,step:'riders',raceSaved:false,stages:[defaultStage(0),defaultStage(1)],mode:'manual'}
    case 'editResources': requireStep(s,['stages','review']);return {...s,step:'resources',raceSaved:false,stages:s.stages.map(x=>({...x,saved:false}))}
    case 'editStage': {
      requireStep(s,['stages']);if(![0,1].includes(a.index))throw Error('Invalid stage.')
      const allowed=['equipment','tactic','bidons','gels','nutrition','roles','commands']
      if(!allowed.includes(a.key))throw Error('Invalid stage field.')
      const st=s.stages[a.index]
      const v=a.key==='roles'||a.key==='commands'?{...st[a.key],[a.id]:a.value}:a.value
      return {...s,mode:'manual',stages:s.stages.map((x,i)=>i===a.index?{...x,[a.key]:v,saved:false}:x)}
    }
    case 'director': requireStep(s,['stages']);if(!s.staff.includes('Sport Director'))throw Error('Assign the practice Sport Director first.');return {...s,mode:'director',stages:[autoStage(s,0),autoStage(s,1)]}
    case 'fastPurchase': {
      requireStep(s,['stages']);const missing=stockShortage(s);return {...s,stock:Object.fromEntries(Object.keys(missing).map(k=>[k,s.stock[k]+missing[k]]))}
    }
    case 'saveStage':
    case 'saveAll': {
      requireStep(s,['stages']);if(!s.raceSaved||!validLineup(s.riders))throw Error('Save the race plan first.')
      const indices=a.type==='saveAll'?[0,1]:[a.index]
      if(indices.some(i=>![0,1].includes(i)||!stageValid(s.stages[i],s.riders)))throw Error('Choose a valid role and command for every rider on the selected stage.')
      if(!enoughStock(s))throw Error('Replenish missing practice supplies first.')
      return {...s,stages:s.stages.map((x,i)=>indices.includes(i)?{...x,saved:true}:x)}
    }
    case 'review':requireStep(s,['stages']);if(!s.stages.every(x=>x.saved)||!enoughStock(s))throw Error('Save both stage plans before continuing.');return {...s,step:'review'}
    case 'backStages':requireStep(s,['review']);return {...s,step:'stages'}
    case 'demoFallback':requireStep(s,['review']);return {...s,fallback:true}
    case 'lock':requireStep(s,['review']);if(!s.fallback||!s.raceSaved||!validLineup(s.riders)||!s.stages.every(x=>x.saved)||!enoughStock(s))throw Error('Complete the plan and minimum-lineup example before locking.');return {...s,locked:true,step:'locked'}
    case 'start':if(s.step!=='locked'||!s.locked)throw Error('Lock the plan first.');return {...s,step:'summary',complete:true}
    default:throw Error('Unknown practice action.')
  }
}
