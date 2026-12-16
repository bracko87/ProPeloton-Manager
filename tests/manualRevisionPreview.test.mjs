import assert from 'node:assert/strict'
import fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { build } from 'esbuild'
import { chromium } from 'playwright-core'

const languages = ['en','de','es','fr','it','hr','sr-Latn','ru']
const sourceCommit = '05d3c571834129147077695ec3900ac0b226d92a'
const sourcePath = 'src/pages/dashboard/manualEnglishRevision.ts'
const normalize = s => s.replace(/\s+/g,' ').trim()
const read = async p => JSON.parse(await fs.readFile(p,'utf8'))
const tmp = await fs.mkdtemp(path.join(os.tmpdir(),'manual-revision-'))
const sourceModule = path.join(tmp,'english.mjs')
await build({entryPoints:[sourcePath],bundle:true,platform:'node',format:'esm',outfile:sourceModule})
const { revisedManualSections: source } = await import('file://' + sourceModule)
assert.equal(source.length,105)
const ids = source.map(s=>s.id)
assert.equal(new Set(ids).size,105)
const categories = [...new Set(source.map(s=>s.category))]
assert.equal(categories.length,17)
const links = source.flatMap(s=>s.relatedLinks??[])
assert.equal(links.length,398)
const internal = links.filter(l=>l.to.includes('?section='))
assert.equal(internal.length,216)
assert.ok(internal.every(l=>ids.includes(new URL(l.to,'https://test.invalid').searchParams.get('section'))))
const shape = s => [s.id,s.details.length,s.facts?.length??0,s.tips?.length??0,(s.relatedLinks??[]).map(l=>l.to)]
const expected = { en: source }
const ui = {}
for (const locale of languages) {
  ui[locale] = await read('src/i18n/locales/'+locale+'/manual.json')
  if (locale==='en') continue
  const p='src/i18n/locales/'+locale+'/manualRevision.json'
  const d=await read(p)
  assert.equal(d.sourceCommit,sourceCommit)
  assert.deepEqual(d.sections.map(shape),source.map(shape),locale+' structure')
  const original=JSON.parse(execFileSync('git',['show','054250f8db630a4836f698ec3ad717623de30ef7:'+p],{encoding:'utf8'}))
  assert.deepEqual(d.sections.slice(0,6),original.sections,locale+' earlier reviewed chapters')
  assert.ok(d.sections.every(s=>[s.title,s.subtitle,s.overview,...s.details,...(s.tips??[]),...(s.facts??[]).flatMap(f=>[f.label,f.value]),...(s.relatedLinks??[]).map(l=>l.label)].every(v=>typeof v==='string'&&v.trim())))
  assert.equal(d.sections.find(s=>s.id==='team-profile-deep').facts[0].value,'/dashboard/teams/:clubId')
  if(locale==='sr-Latn') assert.ok(!/[\u0400-\u04ff]/.test(JSON.stringify(d.sections)), 'Serbian script')
  expected[locale]=d.sections
}
const importLines = languages.map((l,i)=>'import manual'+i+' from "../src/i18n/locales/'+l+'/manual.json"')
const res = languages.map((l,i)=>JSON.stringify(l)+':{manual:manual'+i+'}').join(',')
const fixture = path.resolve('node_modules/.manual-revision-preview-fixture.tsx')
await fs.writeFile(fixture,[
  "import React from 'react'",
  "import { createRoot } from 'react-dom/client'",
  "import { MemoryRouter, useLocation } from 'react-router'",
  "import i18next from 'i18next'",
  "import { I18nextProvider } from 'react-i18next'",
  "import Manual from '../src/pages/dashboard/Manual'",
  "import ManualLegacyLocalizationBridge from '../src/components/i18n/ManualLegacyLocalizationBridge'",
  ...importLines,
  "function TrackRoute(){const l=useLocation();window.__manualRoute=l.pathname+l.search;return null}",
  "const instance=i18next.createInstance()",
  "instance.init({lng:'en',fallbackLng:'en',resources:{"+res+"},interpolation:{escapeValue:false}}).then(()=>{",
  "window.__setManualLanguage=(l)=>instance.changeLanguage(l)",
  "createRoot(document.getElementById('app')!).render(<I18nextProvider i18n={instance}><MemoryRouter initialEntries={['/dashboard/manual']}><TrackRoute/><ManualLegacyLocalizationBridge/><Manual/></MemoryRouter></I18nextProvider>)",
  "})"
].join('\n'))
const previewBundle=path.join(tmp,'preview.js')
const productionBundle=path.join(tmp,'production.js')
for(const [outfile,dev] of [[previewBundle,true],[productionBundle,false]]) {
  await build({entryPoints:[fixture],bundle:true,platform:'browser',format:'iife',jsx:'automatic',outfile,define:{'import.meta.env.DEV':String(dev),'process.env.NODE_ENV':'"production"'},plugins:[{name:'manual-no-backend',setup(build){build.onResolve({filter:/^\.\/supabase$/},args=>args.importer.endsWith('tutorialProgress.ts')?{path:'fake-supabase',namespace:'manual-test'}:null);build.onLoad({filter:/.*/,namespace:'manual-test'},()=>({contents:'export const supabase = {rpc: async () => { throw Error("Unexpected backend call in manual rendering test") }}',loader:'js'}))}}]})
}
const executablePath=execFileSync('sh',['-c','command -v google-chrome || command -v chromium || command -v chromium-browser'],{encoding:'utf8'}).trim()
const browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox']})
try {
  for (const [mode,bundle] of [['preview',previewBundle],['production',productionBundle]]) {
  const page=await browser.newPage({viewport:{width:1440,height:900}})
  await page.route('**/*',r=>r.abort())
  const errors=[]
  page.on('pageerror',e=>errors.push(String(e)))
  async function mount(p,bundle) {
    await p.route('https://manual-preview.invalid/',r=>r.fulfill({contentType:'text/html',body:'<!doctype html><html><body><main style="width:100%;padding:16px;box-sizing:border-box"><div id="app"></div></main></body></html>'}))
    await p.goto('https://manual-preview.invalid/')
    await p.addStyleTag({path:'dist/main.css'})
    await p.addScriptTag({path:bundle})
    await p.waitForFunction(()=>typeof window.__setManualLanguage==='function')
    await p.locator('#manual-section-quick-start').waitFor()
  }
  await mount(page,bundle)
  assert.equal(await page.locator('[data-manual-preview-version]').count(),mode==='preview'?1:0,mode+' preview marker')
  for(const locale of languages){
    await page.evaluate(l=>window.__setManualLanguage(l),locale)
    const first=page.locator('#manual-section-quick-start')
    await page.waitForFunction(title=>document.querySelector('#manual-section-quick-start')?.textContent?.includes(title),expected[locale][0].title)
    const controls=ui[locale].ui
    const search=page.locator('input').first()
    const select=page.locator('select').first()
    await search.fill('')
    await select.selectOption('all')
    await page.getByRole('button',{name:controls.closeAll,exact:true}).click()
    assert.equal(await page.locator('article[id^="manual-section-"]').count(),105,locale+' all chapters')
    assert.equal(await select.locator('option').count(),18,locale+' categories')
    assert.equal(await page.locator('[data-manual-layout="reading"]').count(),0,locale+' closed by default')
    await page.getByRole('button',{name:controls.openVisible,exact:true}).click()
    await page.waitForFunction(()=>document.querySelectorAll('[data-manual-layout="reading"]').length===105)
    const rendered=await page.locator('article[id^="manual-section-"]').evaluateAll(articles=>articles.map(a=>({
      id:a.id.replace('manual-section-',''),
      paragraphs:Array.from(a.querySelectorAll('[data-manual-layout="reading"] p'),p=>p.textContent),
      facts:Array.from(a.querySelectorAll('dl>div'),x=>[x.querySelector('dt')?.textContent,x.querySelector('dd')?.textContent]),
      tips:Array.from(a.querySelectorAll('[data-manual-layout="reading"] aside li'),p=>p.textContent),
      links:Array.from(a.querySelectorAll('a'),a=>[a.textContent,a.getAttribute('href')])
    })))
    assert.equal(rendered.length,105)
    for(let i=0;i<105;i++){
      const e=expected[locale][i],v=rendered[i]
      assert.equal(v.id,e.id)
      assert.deepEqual(v.paragraphs.map(normalize),[e.overview,...e.details].map(normalize),locale+' '+e.id+' paragraphs')
      assert.deepEqual(v.facts.map(f=>f.map(normalize)),(e.facts??[]).map(f=>[normalize(f.label),normalize(f.value)]),locale+' '+e.id+' facts')
      assert.deepEqual(v.tips.map(normalize),(e.tips??[]).map(normalize),locale+' '+e.id+' tips')
      assert.deepEqual(v.links.map(([l,t])=>[normalize(l),t]),(e.relatedLinks??[]).map(l=>[normalize(l.label),l.to]),locale+' '+e.id+' links')
    }
    await page.getByRole('button',{name:controls.closeAll,exact:true}).click()
    await select.selectOption('Getting Started')
    assert.equal(await page.locator('article[id^="manual-section-"]').count(),source.filter(s=>s.category==='Getting Started').length)
    await select.selectOption('all')
    await search.fill(expected[locale][0].title)
    assert.ok(await first.isVisible(),locale+' localized search')
    await search.fill('zzzz_no_manual_section_zzzz')
    assert.equal(await page.locator('article[id^="manual-section-"]').count(),0,locale+' search empty')
    await search.fill('')
    await first.locator('button').first().click()
    const reading=first.locator('[data-manual-layout="reading"]')
    await reading.waitFor()
    for(const width of [1440,390]){
      await page.setViewportSize({width,height:900})
      const metrics=await reading.evaluate(el=>({width:el.getBoundingClientRect().width,available:el.parentElement.clientWidth-parseFloat(getComputedStyle(el.parentElement).paddingLeft)-parseFloat(getComputedStyle(el.parentElement).paddingRight),scroll:document.documentElement.scrollWidth,client:document.documentElement.clientWidth}))
      assert.ok(Math.abs(metrics.width-metrics.available)<3,locale+' reading width '+width)
      assert.ok(metrics.scroll<=metrics.client+2,locale+' horizontal overflow '+width)
    }
    await first.locator('a[href="/dashboard/manual?section=first-purchases"]').click()
    const next=page.locator('#manual-section-first-purchases [data-manual-layout="reading"]')
    await next.waitFor()
    assert.ok((await next.textContent()).includes(expected[locale][1].overview))
    await page.setViewportSize({width:1440,height:900})
    console.log('MANUAL_BROWSER_PASS',mode,locale,'105 sections, 398 links, text, search, categories, deep links, desktop and mobile')
  }
  await page.evaluate(()=>window.__setManualLanguage('en'))
  if(mode==='preview'){
    await page.getByRole('button',{name:ui.en.ui.openVisible,exact:true}).click()
    const launch=page.locator('#manual-section-training button[data-manual-tutorial="training"]')
    await launch.waitFor()
    await launch.click()
    await page.waitForFunction(()=>window.__manualRoute==='/dashboard/training')
    const lesson=await page.evaluate(()=>JSON.parse(sessionStorage.getItem('ppm:manual-lesson-v1')))
    assert.equal(lesson.key,'training')
    assert.equal(lesson.section,'training')
    assert.equal(lesson.index,0)
    assert.equal(await page.evaluate(()=>sessionStorage.getItem('ppm:auto-start-tutorial')),null)
    console.log('MANUAL_CONTEXTUAL_LAUNCH_PASS: actual manual opens an independent training lesson without backend access')
  }else{
    assert.equal(await page.locator('[data-manual-tutorial]').count(),0,'production manual must not show preview lesson buttons')
  }
  assert.deepEqual(errors,[],'browser errors')
  await page.close()
  }
  console.log('PRODUCTION_MANUAL_PASS: all eight languages use revised reading layout; no production preview marker')
} finally {
  await browser.close()
  await fs.rm(fixture,{force:true})
  await fs.rm(tmp,{recursive:true,force:true})
}
