import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import {execFileSync} from 'node:child_process'
import {build} from 'esbuild'
import {chromium} from 'playwright-core'
import {manualLessonLabels} from '../src/lib/manualLessonSession.mjs'
import {PRACTICE_TRANSLATIONS,createPracticeTranslator} from '../src/i18n/tutorialPracticeTranslations.mjs'
const temp=await fs.mkdtemp(path.join(os.tmpdir(),'tutorial-practice-'))
const fixture=path.resolve('node_modules/.tutorial-practice-fixture.tsx')
await fs.writeFile(fixture, "import React from 'react';import{createRoot}from'react-dom/client';import{MemoryRouter,Routes,Route,useLocation}from'react-router';import i18n from 'i18next';import{initReactI18next}from'react-i18next';import Practice,{isTutorialRacePractice}from'../src/components/tutorial/TutorialRacePractice';import{beginManualLesson}from'../src/lib/manualLessonSession.mjs';function Manual(){const location=useLocation();return <h1>Manual section: {new URLSearchParams(location.search).get('section')}</h1>}if(import.meta.env.DEV&&new URLSearchParams(location.search).get('standalone')==='1')beginManualLesson(sessionStorage,{key:'calendar',route:'/dashboard/calendar',section:'stage-plan-deep',steps:['calendar-open-race']});window.__practiceGuard=isTutorialRacePractice;const language=new URLSearchParams(location.search).get('locale')||'en';i18n.use(initReactI18next).init({lng:language,fallbackLng:'en',ns:['tutorials'],defaultNS:'tutorials',resources:{[language]:{tutorials:{ready:'yes'}}}}).then(()=>createRoot(document.getElementById('app')).render(<MemoryRouter initialEntries={['/dashboard/calendar?tutorialPractice=1&practiceDay=2026-03-10']}><Routes><Route path='/dashboard/calendar' element={<Practice/>}/><Route path='/dashboard/race-preparation' element={<Practice/>}/><Route path='/dashboard/training' element={<h1>Training resumed</h1>}/><Route path='/dashboard/manual' element={<Manual/>}/></Routes></MemoryRouter>))")
const preview=path.join(temp,'preview.js'),prod=path.join(temp,'prod.js')
for(const [outfile,dev] of [[preview,true],[prod,false]])await build({entryPoints:[fixture],bundle:true,format:'iife',platform:'browser',jsx:'automatic',outfile,define:{'import.meta.env.DEV':String(dev),'process.env.NODE_ENV':'"production"'}})
const executablePath=execFileSync('sh',['-c','command -v google-chrome || command -v chromium || command -v chromium-browser'],{encoding:'utf8'}).trim()
const browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox']})
try{
 for(const {language,standalone} of [...Object.keys(PRACTICE_TRANSLATIONS).map(language=>({language,standalone:false})),{language:'de',standalone:true}]){
  const tr=createPracticeTranslator(language)
  const page=await browser.newPage({viewport:{width:1440,height:900}})
  const errors=[],network=[]
  page.on('pageerror',e=>errors.push(String(e)))
  const url='https://practice.invalid/?locale='+encodeURIComponent(language)+(standalone?'&standalone=1':'')
  await page.route('**/*',r=>{if(r.request().url().startsWith('http'))network.push(r.request().url());return r.abort()})
  await page.route(url,r=>r.fulfill({contentType:'text/html',body:'<!doctype html><html><body><main id="app"></main></body></html>'}))
  await page.goto(url)
  await page.addStyleTag({path:'dist/main.css'});await page.addScriptTag({path:preview})
  const button=key=>page.getByRole('button',{name:tr(key),exact:true})
  const heading=key=>page.getByRole('heading',{name:tr(key),exact:true})
  await heading('Race Calendar — open the practice race').waitFor()
  await page.getByText(tr('Applications open — 30 game days before (not before season start)'),{exact:true}).waitFor()
  await button('Apply for practice race').click();await heading('Accepted — you now have a place').waitFor()
  await button('Go to Race Preparation').click()
  await page.getByText(tr('Selected {{count}} / {{max}} · minimum {{min}}',{count:0,max:6,min:6}),{exact:true}).waitFor()
  const confirm=button('Confirm six practice riders');assert.equal(await confirm.isDisabled(),true,language)
  assert.equal(await page.getByRole('checkbox',{name:/Jonas Lee/}).isDisabled(),true,language)
  for(const name of ['Alex Morgan','Luca Martin','Sam Novak','Noah Silva','Elias Rossi','Mika Costa'])await page.getByRole('checkbox',{name:new RegExp(name)}).check()
  assert.equal(await confirm.isEnabled(),true,language);await confirm.click()
  await page.getByRole('checkbox',{name:tr('Sport Director'),exact:true}).check();await page.getByRole('checkbox',{name:tr('Team car'),exact:true}).check()
  const equipment=page.locator('select').first()
  await equipment.selectOption('Climbing setup')
  assert.equal(await equipment.inputValue(),'Climbing setup',language)
  assert.equal(await equipment.locator('option:checked').innerText(),tr('Climbing setup'),language)
  await button('Submit practice Race Plan').click()
  await heading('Stage Plans — equipment, roles and commands').waitFor()
  const objective=page.locator('select').first()
  await objective.selectOption('Breakaway opportunity')
  assert.equal(await objective.inputValue(),'Breakaway opportunity',language)
  assert.equal(await objective.locator('option:checked').innerText(),tr('Breakaway opportunity'),language)
  await button('Ask practice Sport Director').click()
  await button('Save all practice stages').click()
  assert.equal(await page.getByRole('alert').innerText(),tr('Replenish missing practice supplies first.'),language)
  await page.setViewportSize({width:390,height:844})
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>document.documentElement.clientWidth+2),false,language+' stage plans overflow')
  await button('Open practice Race Supplies').click();await button('Fast Purchase missing practice supplies').click()
  await button('Save all practice stages').click();await button('Review complete preparation').click()
  await button('Show automatic minimum-lineup example').click();await button('Simulate the 24-hour lock').click()
  assert.equal(await button('Edit locked plan').isDisabled(),true,language)
  await button('Advance practice clock and start race').click()
  await heading('Race process tutorial completed').waitFor()
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>document.documentElement.clientWidth+2),false,language+' summary overflow')
  if(standalone){
   await page.getByRole('button',{name:manualLessonLabels(language).finish,exact:true}).click()
   await page.getByRole('heading',{name:'Manual section: stage-plan-deep'}).waitFor()
   assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:auto-start-tutorial')),null)
   assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:manual-lesson-v1')),null)
  }else{
   await button('Continue normal tutorial — Training').click()
   await page.getByRole('heading',{name:'Training resumed'}).waitFor()
  }
  assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:tutorial-race-practice-v1')),null,language)
  assert.deepEqual(network,[],language);assert.deepEqual(errors,[],language)
  assert.equal(await page.evaluate(()=>window.__practiceGuard('?tutorialPractice=1')),true,language)
  console.log('PRACTICE_BROWSER_PASS: '+language+(standalone?' standalone':' core chain')+' complete interaction, localized labels/errors, canonical values, no network calls, cleanup and mobile')
  await page.close()
 }
 const p=await browser.newPage();await p.route('https://practice.invalid/',r=>r.fulfill({contentType:'text/html',body:'<div id="app"></div>'}));await p.goto('https://practice.invalid/');await p.addScriptTag({path:prod});await p.waitForFunction(()=>typeof window.__practiceGuard==='function');assert.equal(await p.evaluate(()=>window.__practiceGuard('?tutorialPractice=1')),false)
 assert.ok(!(await fs.readFile(prod,'utf8')).includes('Пробная многодневка · 2 этапа'))
 console.log('PRACTICE_BROWSER_PASS: production gate and no translated practice content in production test bundle')
}finally{await browser.close();await fs.rm(fixture,{force:true});await fs.rm(temp,{recursive:true,force:true})}
