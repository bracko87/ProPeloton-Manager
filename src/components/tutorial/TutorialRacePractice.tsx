import React, { useEffect, useState } from 'react'
import { useLocation, useNavigate } from 'react-router'
import { useTranslation } from 'react-i18next'
import { createPracticeTranslator } from '../../i18n/tutorialPracticeTranslations.mjs'
import { readManualLesson, endManualLesson, manualLessonLabels } from '../../lib/manualLessonSession.mjs'
import { createPractice, practiceReducer, RIDERS, STAFF, ASSETS, STAGES, EQUIPMENT, TACTICS, ROLES, COMMANDS, MIN_RIDERS, MAX_RIDERS, fallbackLineup, stockShortage, PRACTICE_VERSION } from '../../lib/tutorialRacePractice.mjs'

const STORAGE='ppm:tutorial-race-practice-v1'
const BTN='rounded-md bg-slate-900 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40'
const ALT='rounded-md border border-slate-300 bg-white px-4 py-2 text-sm font-medium text-slate-900'
const PANEL='rounded-xl border border-slate-200 bg-white p-5 space-y-4'
const LABEL='block min-w-0 text-sm font-medium text-slate-700'
const SELECT='mt-1 min-w-0 w-full rounded-md border border-slate-300 bg-white p-2 text-sm'
const steps=['apply','accepted','riders','resources','stages','review','locked','summary']
const names=['Application','Accepted','Riders','Race Plan','Stage Plans','Review','Locked','Summary']

function readSession(day:string) {
  if(day) {try{return createPractice(day)}catch{return null}}
  try {
    const raw=window.sessionStorage.getItem(STORAGE)
    if(!raw)return null
    const s=JSON.parse(raw)
    if(s.version===PRACTICE_VERSION&&steps.includes(s.step)&&Array.isArray(s.riders)&&Array.isArray(s.stages)&&s.stages.length===2)return s
  } catch {}
  return null
}
export function isTutorialRacePractice(search:string) {
  return import.meta.env.DEV && new URLSearchParams(search).get('tutorialPractice')==='1'
}
export default function TutorialRacePractice(): JSX.Element {
  const location=useLocation(),navigate=useNavigate()
  const { i18n } = useTranslation('tutorials')
  const tr = import.meta.env.DEV ? createPracticeTranslator(i18n.resolvedLanguage ?? i18n.language) : (key: string, _values?: unknown) => key
  const standalone = import.meta.env.DEV && readManualLesson(window.sessionStorage)?.key === 'calendar'
  const lessonLabels = import.meta.env.DEV ? manualLessonLabels(i18n.resolvedLanguage ?? i18n.language) : null
  const day=new URLSearchParams(location.search).get('practiceDay')??''
  const inPreparation=location.pathname.endsWith('/race-preparation')
  const [s,setS]=useState(()=>readSession(day))
  const [error,setError]=useState('')
  const [stageIndex,setStageIndex]=useState(0)
  const [suppliesOpen,setSuppliesOpen]=useState(false)
  const [fallbackOpen,setFallbackOpen]=useState(false)
  useEffect(()=>{
    if(!s)return
    try{window.sessionStorage.setItem(STORAGE,JSON.stringify(s))}catch{}
    if(day)navigate(location.pathname+'?tutorialPractice=1',{replace:true})
  },[s,day,location.pathname,navigate])
  function act(a:any) {
    try {
      const next=practiceReducer(s,a)
      try{window.sessionStorage.setItem(STORAGE,JSON.stringify(next))}catch{}
      setS(next);setError('');return true
    }catch(e){setError(e instanceof Error?e.message:'Practice action failed.');return false}
  }
  function finish() {
    if (standalone) {
      const route = endManualLesson(window.sessionStorage)
      if (route) { navigate(route); return }
    }
    window.sessionStorage.removeItem(STORAGE)
    window.sessionStorage.setItem('ppm:auto-start-tutorial','training')
    navigate('/dashboard/training')
  }
  function exit() {
    if (standalone) {
      const route = endManualLesson(window.sessionStorage)
      if (route) { navigate(route); return }
    }
    window.sessionStorage.removeItem(STORAGE)
    window.sessionStorage.removeItem('ppm:auto-start-tutorial')
    window.sessionStorage.removeItem('ppm:manual-tutorial-chain')
    navigate('/dashboard/calendar')
  }
  if(!s)return <section className={PANEL}><h1 className="text-xl font-semibold">{tr("Tutorial practice race")}</h1><p>{tr("No active practice session. Open the Calendar tutorial to start a new one.")}</p><button className={ALT} onClick={exit}>{standalone ? lessonLabels!.back : tr("Return to Calendar")}</button></section>
  const shortage=stockShortage(s)
  const stage=s.stages[stageIndex]
  const setStage=(key:string,value:any,id?:string)=>act({type:'editStage',index:stageIndex,key,value,id})
  const disabled=s.locked
  return <div data-tutorial-race-practice="true" className="w-full space-y-5 text-slate-900">
    <header className="rounded-xl border-2 border-amber-400 bg-amber-50 p-5 space-y-2">
      <div className="flex flex-wrap justify-between gap-2"><h1 className="text-xl font-bold">{tr("Tutorial only — Practice Tour")}</h1><button className={ALT} onClick={exit}>{standalone ? lessonLabels!.back : tr("Exit practice")}</button></div>
      <p className="font-semibold">{tr("Simulation only. No official entry, club funds, equipment, rider fatigue, rankings, prizes or game clock will change.")}</p>
      <p className="text-sm">{tr("Development preview · upcoming registration policy · synthetic riders and two fictional stages.")}</p>
      <p className="text-sm">{tr("Real game date at entry: {{day}}. Practice start: {{start}} game time. The exercise compresses the normal deadlines.",{day:s.timeline.gameDay,start:s.timeline.startAt})}</p>
      <ol className="flex flex-wrap gap-2" aria-label={tr("Practice progress")}>{names.map((label,i)=><li key={label} className={'rounded-md border px-3 py-1 text-xs '+(steps.indexOf(s.step)===i?'bg-slate-900 text-white':steps.indexOf(s.step)>i?'bg-green-50 text-green-800':'bg-white text-slate-500')}>{i+1}. {tr(label)}</li>)}</ol>
    </header>
    {error&&<p role="alert" className="rounded-lg border border-red-300 bg-red-50 p-3 text-red-800">{tr(error)}</p>}
    {s.step==='apply'&&<section className={PANEL} data-tutorial-target="practice-application">
      <h2 className="text-lg font-bold">{tr("Race Calendar — open the practice race")}</h2>
      <p>{tr("In the real calendar, use the month and category filters. Open a race to check terrain, start date, eligibility, number of riders, travel costs and sponsor objectives. This practice tour is not in the official calendar.")}</p>
      <div className="rounded-lg bg-slate-50 p-4"><h3 className="font-bold">{tr("Practice Tour · 2 stages · exactly 6 riders for this exercise")}</h3><p>{tr("Stage 1: flat road race, 120 km. Stage 2: hilly road race, 140 km.")}</p></div>
      <h3 className="font-semibold">{tr("Normal registration timeline (upcoming policy)")}</h3>
      <dl className="grid gap-3 sm:grid-cols-2">{[
        ['Applications open — 30 game days before (not before season start)',s.timeline.opens],
        ['Preliminary selection — 21 game days before',s.timeline.preliminary??tr('Not applicable: season-start exception')],
        ['Applications close and final acceptance — 14 game days before',s.timeline.final],
        ['All planning locks — 24 game hours before Stage 1',s.timeline.lock],
        ['Race starts',s.timeline.startAt]
      ].map(([label,value])=><div key={label} className="rounded border p-3"><dt className="text-sm font-medium">{tr(label)}</dt><dd className="font-semibold">{value}</dd></div>)}</dl>
      <p>{tr("Preliminary selection is not final acceptance. The application window remains open until the final deadline. Only an accepted entry opens Race Preparation. Early January, special competitions and existing protected windows may differ; always follow the displayed actual deadline. One game day is 12 real hours.")}</p>
      <p className="font-medium">{tr("For this exercise only, the practice entry is immediately accepted regardless of the example dates.")}</p>
      <button className={BTN} onClick={()=>act({type:'apply'})}>{tr("Apply for practice race")}</button>
    </section>}
    {s.step==='accepted'&&<section className={PANEL} data-tutorial-target="practice-accepted"><h2 className="text-lg font-bold">{tr("Accepted — you now have a place")}</h2><p>{tr("Your practice application was automatically accepted. In the actual game, acceptance depends on eligibility, capacity and sporting selection; a provisional place is not guaranteed. Once accepted, open Race Preparation → Accepted Races → Race Plan. You can revise the plan until the exact lock.")}</p><button className={BTN} onClick={()=>{if(act({type:'prepare'}))navigate('/dashboard/race-preparation?tutorialPractice=1')}}>{tr("Go to Race Preparation")}</button></section>}
    {['riders','resources','stages','review','locked','summary'].includes(s.step)&&!inPreparation&&<section className={PANEL}><p>{tr("Continue the practice on Race Preparation.")}</p><button className={BTN} onClick={()=>navigate('/dashboard/race-preparation?tutorialPractice=1')}>{tr("Open practice Race Preparation")}</button></section>}
    {inPreparation&&s.step==='riders'&&<section className={PANEL} data-tutorial-target="practice-riders"><h2 className="text-lg font-bold">{tr("Accepted Races → Race Plan — choose riders")}</h2><p>{tr("Choose your participating squad first. The real race tells you its minimum and maximum. This example needs exactly six. Check fitness, terrain, availability and overlapping assignments. An application is not a rider submission. A saved valid lineup must exist before the exact lock.")}</p><p className="font-bold" aria-live="polite">{tr("Selected {{count}} / {{max}} · minimum {{min}}",{count:s.riders.length,max:MAX_RIDERS,min:MIN_RIDERS})}</p>
      <div className="grid gap-2 sm:grid-cols-2">{RIDERS.map(r=><label key={r.id} className="flex gap-3 rounded border p-3"><input type="checkbox" checked={s.riders.includes(r.id)} disabled={!r.eligible||(!s.riders.includes(r.id)&&s.riders.length>=MAX_RIDERS)} onChange={()=>act({type:'toggleRider',id:r.id})}/><span><strong>{r.name}</strong> · {tr(r.role)}<br/>{tr(r.condition)}</span></label>)}</div><button className={BTN} disabled={s.riders.length!==MIN_RIDERS} onClick={()=>act({type:'confirmRiders'})}>{tr("Confirm six practice riders")}</button></section>}
    {inPreparation&&s.step==='resources'&&<section className={PANEL} data-tutorial-target="practice-resources"><h2 className="text-lg font-bold">{tr("Race Plan — staff, assets and equipment")}</h2><p>{tr("Staff can support tactics, health, recovery and reliability. Assets support travel and racing. Equipment must match the terrain and be available. In a real race, check availability, cost quote, bonuses, condition and overlaps. A staff member or vehicle is not always mandatory; this exercise asks you to select the Sport Director and team car to learn the controls.")}</p>
      <h3 className="font-semibold">{tr("Practice staff")}</h3><div className="flex flex-wrap gap-3">{STAFF.map(x=><label key={x} className="rounded border p-2"><input type="checkbox" checked={s.staff.includes(x)} onChange={()=>act({type:'toggleStaff',id:x})}/> {tr(x)}</label>)}</div>
      <h3 className="font-semibold">{tr("Practice assets")}</h3><div className="flex flex-wrap gap-3">{ASSETS.map(x=><label key={x} className="rounded border p-2"><input type="checkbox" checked={s.assets.includes(x)} onChange={()=>act({type:'toggleAsset',id:x})}/> {tr(x)}</label>)}</div>
      <label className={LABEL}>{tr("Default equipment setup")}<select className={SELECT} value={s.equipment} onChange={e=>act({type:'equipment',value:e.target.value})}>{EQUIPMENT.map(x=><option key={x} value={x}>{tr(x)}</option>)}</select></label>
      <p className="rounded bg-slate-50 p-3">{tr("Practice quote: 0 real club cash. No inventory or assets are reserved. In the real game review the current quote and any warnings before saving; changes remain possible until the race-level lock under the upcoming policy.")}</p><div className="flex flex-wrap gap-2"><button className={ALT} onClick={()=>act({type:'editRiders'})}>{tr("Back to riders")}</button><button className={BTN} disabled={!s.staff.includes('Sport Director')||!s.assets.includes('Team car')} onClick={()=>act({type:'submitRace'})}>{tr("Submit practice Race Plan")}</button></div></section>}
    {inPreparation&&s.step==='stages'&&<section className={PANEL} data-tutorial-target="practice-stage-plan"><h2 className="text-lg font-bold">{tr("Stage Plans — equipment, roles and commands")}</h2><p>{tr("Race Plan is saved. Stage Plans determine what your team actually does on each stage. A flat race favours a sprinter and lead-out; a hilly stage may favour a protected leader or breakaway. Assign compatible roles and commands, choose equipment and supplies, then save. Use the Sport Director to generate a practice suggestion for both stages, or plan manually. Actual automation availability depends on the real feature and access rules.")}</p>
      <div className="flex flex-wrap gap-2">{STAGES.map((x,i)=><button key={x.name} className={stageIndex===i?BTN:ALT} onClick={()=>setStageIndex(i)}>{tr(x.name)} {tr(s.stages[i].saved?'✓ Saved':'· Draft')}</button>)}<button className={ALT} onClick={()=>act({type:'director'})}>{tr("Ask practice Sport Director")}</button></div>
      <label className={LABEL}>{tr("Team objective")}<select className={SELECT} value={stage.tactic} onChange={e=>setStage('tactic',e.target.value)}>{TACTICS.map(x=><option key={x} value={x}>{tr(x)}</option>)}</select></label><label className={LABEL}>{tr("Stage equipment")}<select className={SELECT} value={stage.equipment} onChange={e=>setStage('equipment',e.target.value)}>{EQUIPMENT.map(x=><option key={x} value={x}>{tr(x)}</option>)}</select></label>
      <div className="space-y-2">{s.riders.map(id=><div key={id} className="grid gap-2 rounded border p-3 sm:grid-cols-3"><strong>{RIDERS.find(r=>r.id===id)?.name}</strong><label className={LABEL}>{tr("Rider role")}<select className={SELECT} value={stage.roles[id]??''} onChange={e=>setStage('roles',e.target.value,id)}><option value="">{tr("Choose role")}</option>{ROLES.map(x=><option key={x} value={x}>{tr(x)}</option>)}</select></label><label className={LABEL}>{tr("Individual command")}<select className={SELECT} value={stage.commands[id]??''} onChange={e=>setStage('commands',e.target.value,id)}><option value="">{tr("Choose command")}</option>{COMMANDS.map(x=><option key={x} value={x}>{tr(x)}</option>)}</select></label></div>)}</div>
      <h3 className="font-semibold">{tr("Race supplies per rider")}</h3><div className="grid gap-3 sm:grid-cols-3">{[['bidons',1,10],['gels',0,4],['nutrition',0,2]].map(([k,min,max])=><label key={String(k)} className={LABEL}>{tr(String(k))}<select className={SELECT} value={stage[k]} onChange={e=>setStage(String(k),Number(e.target.value))}>{Array.from({length:Number(max)-Number(min)+1},(_,i)=>Number(min)+i).map(n=><option key={n}>{n}</option>)}</select></label>)}</div>
      <p>{tr("Stock is shared across the two practice stages. Real road stages use bidons, gels and nutrition; usable kit and weather equipment may also matter. Time trials have different supply rules.")}</p>
      <div className="rounded border border-amber-300 bg-amber-50 p-3"><strong>{tr("Stage stock check · total practice race shortage")}</strong><p>{tr("Missing: {{bidons}} bidons · {{gels}} gels · {{nutrition}} nutrition packs.",shortage)}</p><button className={ALT} onClick={()=>setSuppliesOpen(!suppliesOpen)}>{tr("Open practice Race Supplies")}</button>{suppliesOpen&&<div className="mt-2"><p>{tr("In the real game: Equipment → Race Supplies. Check stock before purchasing. Fast Purchase replenishes only the missing quantity without saving or resetting the stage. This is a mock shop; no actual purchases.")}</p><button className={BTN} disabled={!Object.values(shortage).some(n=>Number(n)>0)} onClick={()=>act({type:'fastPurchase'})}>{tr("Fast Purchase missing practice supplies")}</button></div>}</div>
      <div className="flex flex-wrap gap-2"><button className={ALT} onClick={()=>act({type:'editResources'})}>{tr("Edit Race Plan")}</button><button className={BTN} onClick={()=>act({type:'saveStage',index:stageIndex})}>{tr("Save this stage")}</button><button className={BTN} onClick={()=>act({type:'saveAll'})}>{tr("Save all practice stages")}</button><button className={BTN} disabled={!s.stages.every(x=>x.saved)} onClick={()=>act({type:'review'})}>{tr("Review complete preparation")}</button></div>
    </section>}
    {inPreparation&&s.step==='review'&&<section className={PANEL} data-tutorial-target="practice-review"><h2 className="text-lg font-bold">{tr("Ready for the race — verify the deadline")}</h2><p>{tr("Six eligible riders, practice staff/assets, equipment and both stage plans are saved. Under the upcoming rules, the latest valid saved plan finalizes at the exact race-level lock. You can edit before it, not at or after it.")}</p><p className="font-bold">{tr("Do not rely on the automatic lineup fallback. If you have not submitted the required minimum before the lock, the system attempts to select the minimum number of eligible riders. It cannot invent eligible riders or guarantee your preferred lineup or strategy.")}</p><button className={ALT} onClick={()=>{act({type:'demoFallback'});setFallbackOpen(true)}}>{tr("Show automatic minimum-lineup example")}</button>{(fallbackOpen||s.fallback)&&<div className="rounded bg-slate-50 p-3"><p>{tr("Example: only four riders were chosen. The practice system retains those eligible riders and adds two eligible riders to reach six. It excludes the rider with an overlapping race.")}</p><p>{fallbackLineup(s.riders.slice(0,4)).map(id=>RIDERS.find(r=>r.id===id)?.name).join(', ')}</p><p>{tr("This demonstration does not change your saved lineup.")}</p></div>}<div className="flex gap-2 flex-wrap"><button className={ALT} onClick={()=>act({type:'backStages'})}>{tr("Review stage plans")}</button><button className={BTN} disabled={!s.fallback} onClick={()=>act({type:'lock'})}>{tr("Simulate the 24-hour lock")}</button></div></section>}
    {inPreparation&&s.step==='locked'&&<section className={PANEL}><h2 className="text-lg font-bold">{tr("Plan locked — practice start in one simulated hour")}</h2><p>{tr("In the real game the lock occurs 24 game hours before the first stage under the upcoming standard policy. All preparation edits are disabled. The tutorial now skips the waiting period to one simulated hour before the start. No real timer or game-clock change.")}</p><button className={ALT} disabled={disabled}>{tr("Edit locked plan")}</button> <button className={BTN} onClick={()=>act({type:'start'})}>{tr("Advance practice clock and start race")}</button></section>}
    {inPreparation&&s.step==='summary'&&<section className={PANEL}><h2 className="text-lg font-bold">{tr("Race process tutorial completed")}</h2><p>{tr("You applied, received acceptance, selected six eligible riders, submitted a Race Plan, saved both Stage Plans, replenished practice supplies, learned about Sport Director suggestions and automatic minimum-lineup selection, and locked the plan before starting the simulated race.")}</p><p>{tr("No official result was generated. In the actual game, follow the published start and deadlines, then watch the race and review the official results when available. Start your next race preparation as soon as your entry is accepted.")}</p><button className={BTN} onClick={finish}>{standalone ? lessonLabels!.finish : tr("Continue normal tutorial — Training")}</button></section>}
  </div>
}
