import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import {execFileSync} from 'node:child_process'
import {build} from 'esbuild'
import {chromium} from 'playwright-core'
const temp=await fs.mkdtemp(path.join(os.tmpdir(),'tutorial-practice-'))
const fixture=path.resolve('node_modules/.tutorial-practice-fixture.tsx')
await fs.writeFile(fixture, "import React from 'react';import{createRoot}from'react-dom/client';import{MemoryRouter,Routes,Route}from'react-router';import Practice,{isTutorialRacePractice}from'../src/components/tutorial/TutorialRacePractice';window.__practiceGuard=isTutorialRacePractice;createRoot(document.getElementById('app')).render(<MemoryRouter initialEntries={['/dashboard/calendar?tutorialPractice=1&practiceDay=2026-03-10']}><Routes><Route path='/dashboard/calendar' element={<Practice/>}/><Route path='/dashboard/race-preparation' element={<Practice/>}/><Route path='/dashboard/training' element={<h1>Training resumed</h1>}/></Routes></MemoryRouter>)")
const preview=path.join(temp,'preview.js'),prod=path.join(temp,'prod.js')
for(const [outfile,dev] of [[preview,true],[prod,false]])await build({entryPoints:[fixture],bundle:true,format:'iife',platform:'browser',jsx:'automatic',outfile,define:{'import.meta.env.DEV':String(dev),'process.env.NODE_ENV':'"production"'}})
const executablePath=execFileSync('sh',['-c','command -v google-chrome || command -v chromium || command -v chromium-browser'],{encoding:'utf8'}).trim()
const browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox']})
try{
 const page=await browser.newPage({viewport:{width:1440,height:900}})
 const errors=[],network=[]
 page.on('pageerror',e=>errors.push(String(e)))
 await page.route('**/*',r=>{if(r.request().url().startsWith('http'))network.push(r.request().url());return r.abort()})
 await page.route('https://practice.invalid/',r=>r.fulfill({contentType:'text/html',body:'<!doctype html><html><body><main id="app"></main></body></html>'}))
 await page.goto('https://practice.invalid/')
 await page.addStyleTag({path:'dist/main.css'});await page.addScriptTag({path:preview})
 const button=name=>page.getByRole('button',{name,exact:true})
 await button('Apply for practice race').click();await button('Go to Race Preparation').click()
 await page.getByText('Selected 0 / 6',{exact:false}).waitFor()
 const confirm=button('Confirm six practice riders');assert.equal(await confirm.isDisabled(),true)
 assert.equal(await page.getByRole('checkbox',{name:/Jonas Lee/}).isDisabled(),true)
 for(const name of ['Alex Morgan','Luca Martin','Sam Novak','Noah Silva','Elias Rossi','Mika Costa'])await page.getByRole('checkbox',{name:new RegExp(name)}).check()
 assert.equal(await confirm.isEnabled(),true);await confirm.click()
 await page.getByRole('checkbox',{name:'Sport Director',exact:true}).check();await page.getByRole('checkbox',{name:'Team car',exact:true}).check()
 await button('Submit practice Race Plan').click()
 await button('Ask practice Sport Director').click()
 await button('Save all practice stages').click();await page.getByRole('alert').waitFor()
 await button('Open practice Race Supplies').click();await button('Fast Purchase missing practice supplies').click()
 await button('Save all practice stages').click();await button('Review complete preparation').click()
 await button('Show automatic minimum-lineup example').click();await button('Simulate the 24-hour lock').click()
 assert.equal(await button('Edit locked plan').isDisabled(),true)
 await button('Advance practice clock and start race').click()
 await page.getByRole('heading',{name:'Race process tutorial completed'}).waitFor()
 await page.setViewportSize({width:390,height:844})
 const overflow=await page.evaluate(()=>document.documentElement.scrollWidth>document.documentElement.clientWidth+2)
 assert.equal(overflow,false)
 await button('Continue normal tutorial — Training').click();await page.getByRole('heading',{name:'Training resumed'}).waitFor()
 assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:tutorial-race-practice-v1')),null)
 assert.deepEqual(network,[]);assert.deepEqual(errors,[])
 assert.equal(await page.evaluate(()=>window.__practiceGuard('?tutorialPractice=1')),true)
 const p=await browser.newPage();await p.route('https://practice.invalid/',r=>r.fulfill({contentType:'text/html',body:'<div id="app"></div>'}));await p.goto('https://practice.invalid/');await p.addScriptTag({path:prod});await p.waitForFunction(()=>typeof window.__practiceGuard==='function');assert.equal(await p.evaluate(()=>window.__practiceGuard('?tutorialPractice=1')),false)
 console.log('PRACTICE_BROWSER_PASS: complete interaction, no network calls, cleanup, mobile and production gate')
}finally{await browser.close();await fs.rm(fixture,{force:true});await fs.rm(temp,{recursive:true,force:true})}
