import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import {
  MANUAL_LESSON_STORAGE, beginManualLesson, readManualLesson, endManualLesson, manualLessonProgress,
  saveManualLessonStep, manualLessonIsLast, previousManualLessonStep, clearManualLessonIfOutside, manualLessonLabels
} from '../src/lib/manualLessonSession.mjs'

const storage = () => {
  const values = new Map()
  return {getItem: k => values.get(k) ?? null, setItem: (k,v) => values.set(k,String(v)), removeItem: k => values.delete(k)}
}
const lesson = (s,key='training',route='/dashboard/training',section='training') => beginManualLesson(s,{key,route,section,steps:['a','b','c']})
test('manual lesson never changes saved onboarding session/history and clears competing auto-start',()=>{
  const s=storage()
  s.setItem('ppm:tutorial-active-session-v2','overview')
  s.setItem('ppm:tutorial-history-v1','original-history')
  s.setItem('ppm:auto-start-tutorial','squad')
  s.setItem('ppm:manual-tutorial-chain','1')
  lesson(s)
  assert.equal(s.getItem('ppm:auto-start-tutorial'),null)
  assert.equal(s.getItem('ppm:manual-tutorial-chain'),null)
  assert.equal(manualLessonProgress(readManualLesson(s),'training').status,'started')
  assert.equal(manualLessonProgress(readManualLesson(s),'overview').status,'skipped')
  saveManualLessonStep(s,'overview','completed','unexpected')
  saveManualLessonStep(s,'training','started','b')
  assert.equal(readManualLesson(s).index,1)
  assert.equal(s.getItem('ppm:tutorial-active-session-v2'),'overview')
  assert.equal(s.getItem('ppm:tutorial-history-v1'),'original-history')
  assert.equal(endManualLesson(s),'/dashboard/manual?section=training')
  assert.equal(s.getItem(MANUAL_LESSON_STORAGE),null)
})
test('replaying previous/next restores a local step without exposing previous onboarding tutorials',()=>{
  const s=storage()
  lesson(s,'squad','/dashboard/squad','first-squad-deep')
  assert.equal(previousManualLessonStep(s),null)
  saveManualLessonStep(s,'squad','started','c')
  assert.equal(manualLessonIsLast(readManualLesson(s),'3 / 3'),true)
  assert.equal(manualLessonIsLast(readManualLesson(s),'2/3'),false)
  assert.equal(previousManualLessonStep(s),'/dashboard/squad?manualLessonRevision=1')
  assert.equal(readManualLesson(s).index,1)
  assert.equal(previousManualLessonStep(s),'/dashboard/squad?manualLessonRevision=2')
  assert.equal(readManualLesson(s).index,0)
  assert.equal(endManualLesson(s),'/dashboard/manual?section=first-squad-deep')
})
test('calendar walkthrough returns to its manual section',()=>{
  const s=storage()
  lesson(s,'calendar','/dashboard/calendar','stage-plan-deep')
  saveManualLessonStep(s,'calendar','started','c')
  saveManualLessonStep(s,'calendar','completed','c')
  assert.equal(readManualLesson(s).key,'calendar')
  s.setItem('ppm:tutorial-race-practice-v1','fixture')
  assert.equal(endManualLesson(s),'/dashboard/manual?section=stage-plan-deep')
  assert.equal(s.getItem('ppm:tutorial-race-practice-v1'),null)
  assert.equal(s.getItem('ppm:auto-start-tutorial'),null)
  lesson(s,'calendar','/dashboard/calendar','race-preparation')
  clearManualLessonIfOutside(s,'/dashboard/race-preparation','')
  assert.equal(readManualLesson(s),null)
})
test('abandonment clears standalone state and all eight lesson controls are available',()=>{
  const s=storage()
  lesson(s)
  clearManualLessonIfOutside(s,'/dashboard/transfers','')
  assert.equal(readManualLesson(s),null)
  for(const lang of ['en','sr-Latn','de','hr','es','it','fr','ru']){
    const labels=manualLessonLabels(lang)
    assert.ok(labels.finish && labels.back)
    if(lang!=='en')assert.notEqual(labels.finish,'Finish lesson')
  }
})

const read = p => fs.readFile(new URL('../'+p,import.meta.url),'utf8')
const extract = (source,name) => {
  const start = source.indexOf('function '+name+'(')
  assert.ok(start >= 0,name)
  const open = source.indexOf('{',start)
  const end = source.indexOf('\n  }',open)
  assert.ok(end > open,name)
  return source.slice(open+1,end).replaceAll('import.meta.env.DEV','true')
}
const AsyncFunction = Object.getPrototypeOf(async function(){}).constructor
async function exerciseHandler(path,name,vars){
  const source=await read(path)
  const saved=[], auto=storage()
  const window={sessionStorage:auto,location:{hash:''}}
  let routed=''
  const bindings={window,saveTutorialProgress:async(...args)=>{saved.push(args);return {status:args[1]}},navigate:route=>{routed=route},setTutorialMode:()=>{},setMenuTutorialMode:()=>{},setMode:()=>{},setTutorialMessage:()=>{},...vars}
  const run=new AsyncFunction(...Object.keys(bindings),extract(source,name))
  await run(...Object.values(bindings))
  return {route: routed||window.location.hash.replace(/^#/,''),pending:auto.getItem('ppm:auto-start-tutorial'),saved}
}
test('real core next-step handlers join the revised development journey in sequence',async()=>{
  const transitions=[
    ['Overview','handleNextOverviewTutorialStep','overviewTutorialSteps','overview','squad','/dashboard/squad'],
    ['Squad','handleNextSquadTutorialStep','squadTutorialSteps','squad','calendar','/dashboard/calendar'],
    ['Training','handleNextTrainingTutorialStep','trainingTutorialSteps','training','equipment','/dashboard/equipment'],
    ['Equipment','handleNextEquipmentTutorialStep','equipmentTutorialSteps','equipment','facilities','/dashboard/infrastructure'],
    ['Infrastructure','handleNextFacilitiesTutorialStep','facilitiesTutorialSteps','facilities','team-ranking','/dashboard/team-ranking'],
    ['TeamRanking','handleNextTeamRankingTutorialStep','teamRankingTutorialSteps','team-ranking','statistics','/dashboard/statistics'],
    ['Statistics','handleNextStatisticsTutorialStep','statisticsTutorialSteps','statistics','transfers','/dashboard/transfers'],
    ['Transfers','handleNextTransfersTutorialStep','transfersTutorialSteps','transfers','finance','/dashboard/finance'],
    ['Finance','handleNextFinanceTutorialStep','financeTutorialSteps','finance','national-championships','/dashboard/national-ranking']
  ]
  for(const [page,handler,steps,key,next,route] of transitions){
    const result=await exerciseHandler('src/pages/dashboard/'+page+'.tsx',handler,{[steps]:[{key:'last-step'}],tutorialStepIndex:0})
    assert.equal(result.route,route,key)
    assert.equal(result.pending,next,key)
    assert.deepEqual(result.saved[0],[key,'completed','last-step'])
  }
  const calendar=await exerciseHandler('src/pages/dashboard/CalendarPage.tsx','handleNextCalendarTutorialStep',{
    guideRace:null,calendarTutorialSteps:[{key:'calendar-open-race'}],tutorialStepIndex:0
  })
  assert.equal(calendar.route,'/dashboard/training')
  assert.equal(calendar.pending,'training')
  assert.deepEqual(calendar.saved,[['calendar','completed','calendar-open-race']])
})
test('Great Barrier Reef Coast Tour guide is complete in every language and uses no practice route',async()=>{
  const {tourSteps}=await import('../src/lib/indonesiaTour.mjs')
  for(const lang of ['en','de','es','fr','it','hr','sr-Latn','ru']){
    const steps=tourSteps(lang)
    assert.equal(new Set(steps.map(s=>s.key)).size,9)
    assert.ok(steps.every(s=>s.body && s.title==='Great Barrier Reef Coast Tour'))
    assert.equal(steps.at(-1).key,'race-review')
    if(lang!=='en')assert.notEqual(steps[0].body,tourSteps()[0].body)
  }
  for(const path of ['src/App.tsx','src/pages/dashboard/CalendarPage.tsx','src/offlineTutorialPreview.tsx']){
    assert.doesNotMatch(await read(path),/tutorialPractice|TutorialRacePractice|Start practice race/)
  }
})
test('real advanced bridges lead to Menu; Menu stops the chain',async()=>{
  const host=await read('src/components/tutorial/FeatureTutorialHost.tsx')
  const bridges={}
  for(const match of host.matchAll(/'([a-z-]+)': \{\s*nextKey: '([^']+)',\s*nextRoute: '([^']+)',\s*primaryAction: '([^']+)'/g)){
    bridges[match[1]]={nextKey:match[2],nextRoute:match[3],primaryAction:match[4]}
  }
  assert.deepEqual(Object.keys(bridges),['national-championships','national-association','youth-academy'])
  for(const [key,next,route] of [
    ['national-championships','national-association','/dashboard/national-association'],
    ['national-association','youth-academy','/dashboard/youth-academy'],
    ['youth-academy','menu','/dashboard/overview']
  ]){
    const result=await exerciseHandler('src/components/tutorial/FeatureTutorialHost.tsx','continueCoreBridge',{CORE_BRIDGE_FLOW:bridges,module:{key,steps:[{key:'last-step'}]},stepIndex:0})
    assert.equal(result.pending,next)
    assert.equal(result.route,route)
    assert.deepEqual(result.saved[0],[key,'completed','last-step'])
  }
  const menu=await exerciseHandler('src/pages/dashboard/Overview.tsx','handleNextMenuTutorialStep',{menuTutorialSteps:[{key:'menu-finished'}],menuTutorialStepIndex:0})
  assert.equal(menu.route,'')
  assert.equal(menu.pending,null)
  assert.deepEqual(menu.saved[0],['menu','completed','menu-finished'])
})

test('December guide waits for the race link and leads from detail to Training',async()=>{
  const calendar='src/pages/dashboard/CalendarPage.tsx'
  const detail='src/pages/dashboard/RaceDetailPage.tsx'
  const guideRace={id:'december'}
  const waiting=await exerciseHandler(calendar,'handleNextCalendarTutorialStep',{
    guideRace,calendarTutorialSteps:[{key:'calendar-open-race'}],tutorialStepIndex:0
  })
  assert.equal(waiting.route,'')
  assert.deepEqual(waiting.saved,[])
  let opened
  const link=await exerciseHandler(calendar,'openGuidedRace',{
    guideRace,guideActive:true,readManualLesson:()=>null,openRaceDetail:r=>{opened=r}
  })
  assert.equal(opened,guideRace)
  assert.equal(link.pending,'race-detail')
  const {tourSteps}=await import('../src/lib/indonesiaTour.mjs')
  const raceDetailTutorialSteps=tourSteps().slice(1)
  const source=await read(detail)
  for(const step of raceDetailTutorialSteps)assert.ok(source.includes('data-tutorial-target="'+step.target+'"'),step.target)
  const done=await exerciseHandler(detail,'handleNextRaceDetailTutorialStep',{raceDetailTutorialSteps,tutorialStepIndex:raceDetailTutorialSteps.length-1})
  assert.equal(done.route,'/dashboard/race-preparation')
  assert.equal(done.pending,'race-preparation')
  const {preparationGuide}=await import('../src/lib/preparationGuide.mjs')
  const racePreparationTutorialSteps=preparationGuide()
  for(const lang of ['en','de','es','it','fr','ru','sr-Latn','hr']){
    const steps=preparationGuide(lang)
    assert.equal(steps.length,14)
    assert.ok(steps.every(s=>s.body && s.target))
    assert.match(steps[1].body,/5–6/)
    assert.match(steps[3].body,/0–7/)
    assert.match(steps[4].body,/24/)
    assert.match(steps[13].body,/3/)
  }
  const prep=await exerciseHandler('src/pages/dashboard/RacePreparation.tsx','handleNextRacePreparationTutorialStep',{racePreparationTutorialSteps,tutorialStepIndex:13})
  assert.equal(prep.route,'/dashboard/training')
  assert.equal(prep.pending,'training')
})

test('the guide renders the actual preparation workspace with an isolated target for every step',async()=>{
  const source=await read('src/pages/dashboard/RacePreparation.tsx')
  const {preparationGuide}=await import('../src/lib/preparationGuide.mjs')
  const lesson=source.split('if (guiding) {')[1].split('  if (loading)')[0]
  assert.match(lesson,/<PreparationWorkspace key=\{tab\} exampleTab=\{tab\}/)
  assert.match(lesson,/setAttribute\("inert"/)
  const fixture=source.split('if (exampleTab) {')[1].split('const tabFromUrl')[0]
  assert.doesNotMatch(fixture,/setClubId|supabase|handleSubmit|handleSave|loadPage|saveRaceStagePlan/)
  assert.match(fixture,/setLoading\(false\);\s*return;/)
  for(const step of preparationGuide())assert.ok(source.includes('"'+step.target+'"'),step.target)
  assert.match(source,/STAGE_PLAN_LOCK_HOURS_BEFORE_START = 3/)
})
