import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import {execFileSync} from 'node:child_process'
import {build} from 'esbuild'
import {chromium} from 'playwright-core'

const temp=await fs.mkdtemp(path.join(os.tmpdir(),'manual-lesson-'))
const fixture=path.resolve('node_modules/.manual-lesson-fixture.tsx')
await fs.writeFile(fixture, `
import React,{useEffect,useState} from 'react'
import {createRoot} from 'react-dom/client'
import {HashRouter,Routes,Route,useLocation,useNavigate} from 'react-router'
import i18n from 'i18next'
import {initReactI18next} from 'react-i18next'
import TutorialOverlay from '../src/components/tutorial/TutorialOverlay'
import {getTutorialProgress,saveTutorialProgress} from '../src/lib/tutorialProgress'
import {beginManualLesson,readManualLesson} from '../src/lib/manualLessonSession.mjs'
import {advancedTutorialModules} from '../src/lib/advancedTutorials'
import {overviewTutorialSteps,squadTutorialSteps,calendarTutorialSteps,trainingTutorialSteps,equipmentTutorialSteps,facilitiesTutorialSteps,teamRankingTutorialSteps,statisticsTutorialSteps,transfersTutorialSteps,financeTutorialSteps,menuTutorialSteps} from '../src/lib/tutorials'
const core = [
 ['overview','/dashboard/overview',overviewTutorialSteps],
 ['squad','/dashboard/squad',squadTutorialSteps],
 ['calendar','/dashboard/calendar',calendarTutorialSteps],
 ['training','/dashboard/training',trainingTutorialSteps],
 ['equipment','/dashboard/equipment',equipmentTutorialSteps],
 ['facilities','/dashboard/infrastructure',facilitiesTutorialSteps],
 ['team-ranking','/dashboard/team-ranking',teamRankingTutorialSteps],
 ['statistics','/dashboard/statistics',statisticsTutorialSteps],
 ['transfers','/dashboard/transfers',transfersTutorialSteps],
 ['finance','/dashboard/finance',financeTutorialSteps],
 ['menu','/dashboard/overview',menuTutorialSteps]
].map(([key,route,steps])=>({key,route,steps}))
const lessons=[...core,...advancedTutorialModules.filter(x=>['national-championships','national-association','youth-academy','developing-team'].includes(x.key))]
const sectionFor = key => 'section-'+key
window.__lessonList=lessons.map(x=>({key:x.key,count:x.steps.length,route:x.route,section:sectionFor(x.key)}))
window.__rpcCalls=0
sessionStorage.setItem('ppm:tutorial-history-v1','original-history')
sessionStorage.setItem('ppm:tutorial-active-session-v2','original-active')
function Manual(){
 const location=useLocation(),navigate=useNavigate()
 return <main><h1>Manual fixture</h1><p>{new URLSearchParams(location.search).get('section')}</p>{lessons.map(m=><button key={m.key} onClick={()=>{
  beginManualLesson(sessionStorage,{key:m.key,route:m.route,section:sectionFor(m.key),steps:m.steps.map(s=>s.key)})
  navigate(m.route)
 }}>{m.key}</button>)}</main>
}
function Lesson(){
 const [index,setIndex]=useState(-1)
 const session=readManualLesson(sessionStorage)
 const module=lessons.find(x=>x.key===session?.key)
 if(!session||!module)throw Error('Missing manual lesson')
 useEffect(()=>{void(async()=>{
  const progress=await getTutorialProgress(module.key)
  const unrelated=await getTutorialProgress(module.key==='overview'?'squad':'overview')
  if(unrelated?.status!=='skipped')throw Error('Competing tutorial not suppressed')
  setIndex(module.steps.findIndex(s=>s.key===progress?.last_step_key))
 })()},[])
 if(index<0)return null
 const step=module.steps[index],last=index===module.steps.length-1
 function forbidden(){throw Error('Standalone lesson ran original completion/skip callback')}
 return <div><h1>Lesson fixture: {module.key}</h1><TutorialOverlay open title={step.title} body={step.body} stepLabel={String(index+1)+'/'+module.steps.length} primaryAction={last?'Continue core chain':'Next'} secondaryAction="Skip tutorial" onClose={forbidden} onDismiss={forbidden} onSecondary={forbidden} onPrimary={()=>{void(async()=>{
  if(last){if(module.key==='calendar'){(window as any).__calendarPracticeRequested=true;return}forbidden();return}
  await saveTutorialProgress(module.key,'started',module.steps[index+1].key)
  setIndex(index+1)
 })()}}/></div>
}
function LessonRoute(){const l=useLocation();return <Lesson key={l.pathname+l.search}/>}
i18n.use(initReactI18next).init({lng:'en',fallbackLng:'en',ns:['tutorials'],defaultNS:'tutorials',resources:{en:{tutorials:{ready:'yes'}}}}).then(()=>createRoot(document.getElementById('app')).render(<HashRouter><Routes><Route path='/dashboard/manual' element={<Manual/>}/><Route path='/dashboard/*' element={<LessonRoute/>}/></Routes></HashRouter>))
`)
const outfile=path.join(temp,'preview.js')
await build({entryPoints:[fixture],outfile,bundle:true,format:'iife',platform:'browser',jsx:'automatic',define:{'import.meta.env.DEV':'true','process.env.NODE_ENV':'"production"'},plugins:[{
 name:'forbid-real-backend',
 setup(build){
  build.onResolve({filter:/^\.\/supabase$/},args=>args.importer.endsWith('tutorialProgress.ts')?{path:'fake-supabase',namespace:'tutorial-test'}:null)
  build.onLoad({filter:/.*/,namespace:'tutorial-test'},()=>({contents:'export const supabase = {rpc: async () => { window.__rpcCalls++; throw Error("Unexpected backend call") }}',loader:'js'}))
 }
}]})
const executablePath=execFileSync('sh',['-c','command -v google-chrome || command -v chromium || command -v chromium-browser'],{encoding:'utf8'}).trim()
const browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox']})
try{
 const page=await browser.newPage({viewport:{width:1440,height:900}})
 const errors=[],network=[]
 page.on('pageerror',e=>errors.push(String(e)))
 await page.route('**/*',r=>{if(r.request().url().startsWith('http'))network.push(r.request().url());return r.abort()})
 await page.route('https://manual.invalid/',r=>r.fulfill({contentType:'text/html',body:'<!doctype html><html><body><main id="app"></main></body></html>'}))
 await page.goto('https://manual.invalid/#/dashboard/manual')
 await page.addStyleTag({path:'dist/main.css'});await page.addScriptTag({path:outfile})
 await page.getByRole('heading',{name:'Manual fixture'}).waitFor()
 const lessons=await page.evaluate(()=>window.__lessonList)
 assert.equal(lessons.length,15)
 for(const lesson of lessons){
  await page.getByRole('button',{name:lesson.key,exact:true}).click()
  await page.getByRole('heading',{name:'Lesson fixture: '+lesson.key}).waitFor()
  const aside=page.locator('aside')
  await aside.getByText('1/'+lesson.count,{exact:true}).waitFor()
  for(let i=1;i<lesson.count;i++){
   await aside.getByRole('button',{name:'Next',exact:true}).click()
   await aside.getByText(String(i+1)+'/'+lesson.count,{exact:true}).waitFor()
   if(lesson.key==='squad'&&i===1){
    await aside.getByRole('button',{name:'Previous',exact:true}).click()
    await aside.getByText('1/'+lesson.count,{exact:true}).waitFor()
    await aside.getByRole('button',{name:'Next',exact:true}).click()
    await aside.getByText('2/'+lesson.count,{exact:true}).waitFor()
   }
  }
  if(lesson.key==='calendar'){
   await aside.getByRole('button',{name:'Continue core chain',exact:true}).click()
   await page.waitForFunction(()=>window.__calendarPracticeRequested===true)
   await aside.getByRole('button',{name:'Return to manual',exact:true}).click()
  } else {
   await aside.getByRole('button',{name:'Finish lesson',exact:true}).click()
  }
  await page.getByRole('heading',{name:'Manual fixture'}).waitFor()
  assert.equal(await page.evaluate(()=>location.hash),'#/dashboard/manual?section='+lesson.section)
  assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:manual-lesson-v1')),null)
  assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:auto-start-tutorial')),null)
  console.log('MANUAL_LESSON_BROWSER_PASS: '+lesson.key+' ('+lesson.count+' steps)')
 }
 await page.getByRole('button',{name:'overview',exact:true}).click()
 await page.locator('aside').getByRole('button',{name:'Return to manual',exact:true}).click()
 await page.getByRole('heading',{name:'Manual fixture'}).waitFor()
 assert.equal(await page.evaluate(()=>window.__rpcCalls),0)
 assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:tutorial-history-v1')),'original-history')
 assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:tutorial-active-session-v2')),'original-active')
 assert.deepEqual(network,[])
 assert.deepEqual(errors,[])
 console.log('MANUAL_LESSON_BROWSER_PASS: all sections, previous step, cancel, no backend calls or onboarding changes')
}finally{await browser.close();await fs.rm(fixture,{force:true});await fs.rm(temp,{recursive:true,force:true})}
