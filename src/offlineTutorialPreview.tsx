import React, { useEffect, useMemo, useState } from 'react'
import './shadcn.css'
import './mobile-responsive.css'
import { createRoot } from 'react-dom/client'
import { I18nextProvider } from 'react-i18next'
import { MemoryRouter } from 'react-router'
import i18n from './i18n'
import TutorialOverlay from './components/tutorial/TutorialOverlay'
import TutorialRacePractice from './components/tutorial/TutorialRacePractice'
import ManualLegacyLocalizationBridge from './components/i18n/ManualLegacyLocalizationBridge'
import Manual from './pages/dashboard/Manual'
import { advancedTutorialModules } from './lib/advancedTutorials'
import {
  overviewTutorialSteps, squadTutorialSteps, trainingTutorialSteps, equipmentTutorialSteps,
  facilitiesTutorialSteps, calendarTutorialSteps, teamRankingTutorialSteps, statisticsTutorialSteps,
  transfersTutorialSteps, financeTutorialSteps, menuTutorialSteps, type TutorialStep,
} from './lib/tutorials'

// Development-only acceptance surface. Never included in the production entry point.
type PreviewModule = { key: string; label: string; route: string; steps: TutorialStep[] }
const modules: PreviewModule[] = [
  { key:'overview', label:'Overview', route:'/dashboard/overview', steps:overviewTutorialSteps },
  { key:'squad', label:'Squad', route:'/dashboard/squad', steps:squadTutorialSteps },
  { key:'calendar', label:'Calendar', route:'/dashboard/calendar', steps:calendarTutorialSteps },
  { key:'training', label:'Training', route:'/dashboard/training', steps:trainingTutorialSteps },
  { key:'equipment', label:'Equipment', route:'/dashboard/equipment', steps:equipmentTutorialSteps },
  { key:'facilities', label:'Infrastructure', route:'/dashboard/infrastructure', steps:facilitiesTutorialSteps },
  { key:'team-ranking', label:'Team Ranking', route:'/dashboard/team-ranking', steps:teamRankingTutorialSteps },
  { key:'statistics', label:'Statistics', route:'/dashboard/statistics', steps:statisticsTutorialSteps },
  { key:'transfers', label:'Transfers', route:'/dashboard/transfers', steps:transfersTutorialSteps },
  { key:'finance', label:'Finance', route:'/dashboard/finance', steps:financeTutorialSteps },
  ...advancedTutorialModules.filter(m=>['national-championships','national-association','youth-academy'].includes(m.key)).map(m=>({key:m.key,label:m.title,route:m.route,steps:m.steps})),
  { key:'menu', label:'Menu / notifications / Coins / Premium', route:'/dashboard/overview', steps:menuTutorialSteps },
]
const languages=[['en','English'],['de','Deutsch'],['es','Español'],['fr','Français'],['it','Italiano'],['hr','Hrvatski'],['sr-Latn','Srpski'],['ru','Русский']]
const targets=['overview-attention','overview-manager-focus','overview-next-team-race','overview-last-team-race','overview-main-sponsor','squad-riders-table','squad-rider-view-button','squad-developing-team','squad-staff','facilities-buildings','facilities-assets','header-menu','header-notifications','header-coins','header-premium','header-membership','header-vote-for-us']
const targetLabels:Record<string,string>={
  'overview-attention':'Staff briefing','overview-manager-focus':'Club priorities','overview-next-team-race':'Next team race','overview-last-team-race':'Last team race','overview-main-sponsor':'Main sponsor',
  'squad-riders-table':'Rider list','squad-rider-view-button':'View rider','squad-developing-team':'Developing Team','squad-staff':'Staff',
  'facilities-buildings':'Facilities','facilities-assets':'Team assets','header-menu':'Menu','header-notifications':'Notifications','header-coins':'Coins','header-premium':'Premium','header-membership':'Premium','header-vote-for-us':'Vote for us',
}
const targetClass='rounded-lg border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 shadow-sm'

function Preview(): JSX.Element {
  const [view,setView]=useState<'tutorial'|'manual'|'practice'>('tutorial')
  const [moduleIndex,setModuleIndex]=useState(0)
  const [stepIndex,setStepIndex]=useState(0)
  const [practicePath,setPracticePath]=useState('/dashboard/calendar')
  const module=modules[moduleIndex], step=module.steps[stepIndex]
  useEffect(()=>{ document.title='ProPeloton Manager — OFFLINE tutorial acceptance preview' },[])
  useEffect(()=>{ setStepIndex(0) },[moduleIndex])
  useEffect(()=>{
    const deny=()=>{ throw new Error('OFFLINE PREVIEW: network access is disabled') }
    const originalFetch=globalThis.fetch, originalXHR=globalThis.XMLHttpRequest, originalWS=globalThis.WebSocket, originalES=globalThis.EventSource
    globalThis.fetch=deny as typeof fetch
    class BlockedXHR { open(){deny()} send(){deny()} setRequestHeader(){} abort(){} }
    class BlockedSocket { constructor(){deny()} }
    ;(globalThis as any).XMLHttpRequest=BlockedXHR
    ;(globalThis as any).WebSocket=BlockedSocket
    ;(globalThis as any).EventSource=BlockedSocket
    return ()=>{globalThis.fetch=originalFetch;(globalThis as any).XMLHttpRequest=originalXHR;(globalThis as any).WebSocket=originalWS;(globalThis as any).EventSource=originalES}
  },[])
  const target=step?.target
  const mockTargets=useMemo(()=>targets.map(id=><div key={id} data-tutorial-target={id} className={targetClass}><span className="font-medium">{targetLabels[id]??id}</span><span className="ml-2 text-xs text-slate-400">offline placeholder</span></div>),[])
  const next=()=>{if(stepIndex<module.steps.length-1)setStepIndex(i=>i+1);else if(moduleIndex<modules.length-1){setModuleIndex(i=>i+1);setStepIndex(0)}}
  const prev=()=>{if(stepIndex>0)setStepIndex(i=>i-1);else if(moduleIndex>0){const n=moduleIndex-1;setModuleIndex(n);setStepIndex(modules[n].steps.length-1)}}
  const resetPractice=()=>{sessionStorage.removeItem('ppm:tutorial-race-practice-v1');setPracticePath('/dashboard/calendar?tutorialPractice=1&practiceDay=2026-03-10');setView('practice')}
  return <div className="min-h-screen bg-slate-100 text-slate-900">
    <header className="sticky top-0 z-[1100] border-b border-amber-300 bg-amber-50 px-4 py-3 shadow-sm">
      <div className="mx-auto flex max-w-[1500px] flex-wrap items-center gap-3">
        <strong className="text-sm">OFFLINE ACCEPTANCE PREVIEW</strong>
        <span className="rounded-full bg-green-100 px-3 py-1 text-xs font-semibold text-green-800">LIVE database blocked</span>
        <button className="rounded-md bg-slate-900 px-3 py-2 text-xs text-white" onClick={()=>setView('tutorial')}>Tutorial</button>
        <button className="rounded-md border bg-white px-3 py-2 text-xs" onClick={()=>setView('manual')}>Manual</button>
        <button className="rounded-md border bg-white px-3 py-2 text-xs" onClick={resetPractice}>Practice race</button>
        <label className="ml-auto text-xs">Language <select className="ml-2 rounded border bg-white p-2" value={i18n.resolvedLanguage??i18n.language} onChange={e=>void i18n.changeLanguage(e.target.value)}>{languages.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
      </div>
    </header>
    {view==='manual'?<main className="mx-auto max-w-[1500px] p-5"><ManualLegacyLocalizationBridge/><MemoryRouter initialEntries={['/dashboard/manual']}><Manual/></MemoryRouter></main>:null}
    {view==='practice'?<main className="mx-auto max-w-[1500px] p-5"><MemoryRouter key={practicePath} initialEntries={[practicePath]}><TutorialRacePractice/></MemoryRouter></main>:null}
    {view==='tutorial'?<main className="mx-auto max-w-[1500px] p-5">
      <section className="mb-5 rounded-xl border bg-white p-5 shadow-sm">
        <h1 className="text-2xl font-semibold">Tutorial acceptance walkthrough</h1>
        <p className="mt-2 text-sm text-slate-600">This page uses the real tutorial step definitions and real tutorial overlay, but only simulated dashboard placeholders. It never authenticates and never calls Supabase.</p>
        <div className="mt-4 flex flex-wrap gap-2">{modules.map((m,i)=><button key={m.key} onClick={()=>setModuleIndex(i)} className={'rounded-md px-3 py-2 text-xs '+(i===moduleIndex?'bg-slate-900 text-white':'border bg-white')}>{i+1}. {m.label}</button>)}</div>
        <div className="mt-4 flex flex-wrap gap-2"><button className="rounded-md border bg-white px-3 py-2 text-sm disabled:opacity-40" disabled={moduleIndex===0&&stepIndex===0} onClick={prev}>Previous</button><button className="rounded-md bg-yellow-400 px-4 py-2 text-sm" onClick={next}>{moduleIndex===modules.length-1&&stepIndex===module.steps.length-1?'Finish review':'Next'}</button><span className="self-center text-sm text-slate-500">{module.label} · {stepIndex+1}/{module.steps.length}</span></div>
      </section>
      <section className="rounded-xl border bg-slate-50 p-5">
        <h2 className="text-lg font-semibold">Simulated {module.label} page</h2>
        <p className="mt-1 text-sm text-slate-500">The highlighted tutorial target, when a step has one, points to one of these safe placeholders.</p>
        <div className="mt-4 grid gap-2 sm:grid-cols-2 lg:grid-cols-4">{mockTargets}</div>
      </section>
      <TutorialOverlay open title={step.title} body={step.body} accessNote={step.accessNote} tip={step.tip} stepLabel={`${stepIndex+1} / ${module.steps.length}`} primaryAction={step.primaryAction??'Next'} secondaryAction={step.secondaryAction} onPrimary={next} onSecondary={next} onClose={()=>{}} compact={step.compact}/>
      {target?<style>{`[data-tutorial-target="${target}"]{outline:4px solid #facc15;outline-offset:3px}`}</style>:null}
    </main>:null}
  </div>
}
createRoot(document.getElementById('offline-preview-root')!).render(<I18nextProvider i18n={i18n}><Preview/></I18nextProvider>)
