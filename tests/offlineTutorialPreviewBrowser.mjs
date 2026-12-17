import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { build } from 'esbuild'
import { chromium } from 'playwright-core'

const tmp=await fs.mkdtemp(path.join(os.tmpdir(),'ppm-offline-preview-'))
const outfile=path.join(tmp,'preview.js')
await build({entryPoints:['src/offlineTutorialPreview.tsx'],bundle:true,platform:'browser',format:'iife',jsx:'automatic',outfile,define:{'import.meta.env':JSON.stringify({DEV:true,PROD:false,MODE:'development',BASE_URL:'/'})},plugins:[{name:'offline-supabase',setup(b){b.onResolve({filter:/^\.\/supabase$/},a=>a.importer.endsWith('tutorialProgress.ts')?{path:'blocked-supabase',namespace:'offline'}:null);b.onLoad({filter:/.*/,namespace:'offline'},()=>({contents:'export const supabase={rpc:async()=>{throw Error("OFFLINE TEST: Supabase RPC attempted")}}',loader:'js'}))}}]})
const executablePath=execFileSync('sh',['-c','command -v google-chrome || command -v chromium || command -v chromium-browser'],{encoding:'utf8'}).trim()
const browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox']})
try{
 const page=await browser.newPage({viewport:{width:1440,height:900}})
 let external=0
 await page.route('**/*',route=>{const u=new URL(route.request().url());if(u.origin==='https://offline-preview.invalid')return route.continue();external++;return route.abort()})
 await page.route('https://offline-preview.invalid/',r=>r.fulfill({contentType:'text/html',body:'<!doctype html><html><body><div id="offline-preview-root"></div></body></html>'}))
 const errors=[];page.on('pageerror',e=>errors.push(String(e)))
 await page.goto('https://offline-preview.invalid/')
 await page.addStyleTag({path:'dist/main.css'}).catch(()=>{})
 await page.addScriptTag({path:outfile})
 await page.getByText('OFFLINE ACCEPTANCE PREVIEW',{exact:true}).waitFor()
 await page.getByText('LIVE database blocked',{exact:true}).waitFor()
 assert.equal(external,0)
 assert.equal(await page.locator('[data-tutorial-overlay-panel="true"]').count(),1)
 for(const label of ['Overview','Squad','Calendar','Training','Equipment','Infrastructure','Team Ranking','Statistics','Transfers','Finance','National Championships & National Ranking','National Association & National Team','Youth Academy / U16','Menu / notifications / Coins / Premium']){
   await page.getByRole('button',{name:label,exact:false}).first().evaluate(el=>el.click())
   await page.locator('[data-tutorial-overlay-panel="true"]').waitFor()
 }
 await page.getByRole('button',{name:'Manual',exact:true}).click()
 await page.locator('#manual-section-quick-start').waitFor()
 await page.getByRole('button',{name:'Tutorial',exact:true}).click()
 await page.getByRole('button',{name:'3. Calendar',exact:true}).evaluate(el=>el.click())
 const panel=page.locator('[data-tutorial-overlay-panel="true"]')
 for(let i=1;i<=11;i++){
   await panel.getByText(i+' / 11',{exact:true}).waitFor()
   if(i>=3)await panel.getByText('Great Barrier Reef Coast Tour',{exact:true}).waitFor()
   await panel.getByRole('button',{name:i===11?'Race Preparation':'Next',exact:true}).evaluate(el=>el.click())
 }
 for(let i=1;i<=14;i++){
   await panel.getByText(i+' / 14',{exact:true}).waitFor()
   await panel.getByRole('button',{name:i===14?'Continue to Training':'Next',exact:true}).evaluate(el=>el.click())
 }
 await page.getByText('Simulated Training page',{exact:true}).waitFor()
 assert.equal(external,0)
 assert.deepEqual(errors,[])
 console.log('OFFLINE_ACCEPTANCE_PREVIEW_PASS: tutorial, manual and Great Barrier Reef Coast Tour render with zero external requests')
}finally{await browser.close();await fs.rm(tmp,{recursive:true,force:true})}
