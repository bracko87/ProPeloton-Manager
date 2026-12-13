// Run after npm run build. A real Chromium rendering test using the production CSS
// and actual shared race-strip components, with deterministic local artwork.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, mkdtempSync, rmSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { spawnSync } from 'node:child_process'
import { buildSync } from 'esbuild'
const race = readFileSync('src/pages/dashboard/RaceDetailPage.tsx','utf8')
const national = readFileSync('src/pages/dashboard/NationalChampionshipRacePage.tsx','utf8')
function section(start,end) {
  const a=race.indexOf(start), b=race.indexOf(end,a)
  assert.ok(a>=0&&b>a, start)
  return race.slice(a,b)
}
assert.ok(national.includes('<NationalRiderJerseyStrip url={url} name={name} />'))
const art='data:image/svg+xml,'+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><rect width="100" height="100" fill="#176cbd"/><rect y="40" width="100" height="12" fill="#df2929"/></svg>')
const src=[
  "import React,{useState,useEffect,useLayoutEffect,useRef} from 'react'; import {createRoot} from 'react-dom/client';",
  'const ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL='+JSON.stringify(art)+'; const NATIONAL_FREE_AGENT_JERSEY_URL=ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL;',
  "const RESULT_TEAM_NAME_TRUNCATE_CLASS='truncate'; function getParticipantTeamName(t){return t.team_name_snapshot}",
  section('function useResilientRaceAsset(', 'function TeamLogo('),
  section('function raceJerseyAssetUrl(', 'function parseDateOnly(').replace('const ORPHAN_RESULT_TEAM_GENERIC_JERSEY_URL = DEFAULT_TEAM_JERSEY_URL',''),
  section('export function NationalRiderJerseyStrip(', '/**'),
  'const url='+JSON.stringify(art)+'; const logo='+JSON.stringify('data:image/svg+xml,'+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40"><rect width="40" height="40" fill="black"/></svg>'))+';',
  "function App(){const [team,setTeam]=useState([]);useEffect(()=>{setTeam([{id:'club-a',team_name_snapshot:'Test club',jersey_url_snapshot:logo,logo_url_snapshot:logo}]);const timer=setTimeout(()=>{setTeam([{id:'club-a',team_name_snapshot:'Test club',jersey_url_snapshot:url,logo_url_snapshot:logo}]);document.body.dataset.kitResolved='yes'},300);return ()=>clearTimeout(timer)},[]);return <div className='ui-modernized-shell'><div><main><div style={{width:240}}><ResultTeamJerseyCell teamId='club-a' teamName='Test club' participantTeams={team} onOpenTeamProfile={()=>{document.body.dataset.profile='club-a'}}/></div><div style={{width:240}}><NationalRiderJerseyStrip url={url} name='NC club'/></div><div style={{width:240}}><ResultTeamJerseyCell teamId='bad-kit' teamName='Missing kit' participantTeams={[{id:'bad-kit',team_name_snapshot:'Missing kit',jersey_url_snapshot:'data:image/png;base64,invalid',primary_color:'#176cbd'}]} onOpenTeamProfile={()=>{}}/></div><div id='normal' className='bg-gradient-to-b from-white to-slate-950'>Ordinary surface</div></main></div></div>}",
  "let logoSeen=false;new MutationObserver(records=>{for(const r of records){if(r.type==='attributes'&&r.target.getAttribute('src')===logo)logoSeen=true;for(const n of r.addedNodes){if(n.nodeType===1&&(n.getAttribute('src')===logo||[...n.querySelectorAll('img')].some(i=>i.getAttribute('src')===logo)))logoSeen=true}}}).observe(document.getElementById('root'),{subtree:true,childList:true,attributes:true,attributeFilter:['src']});createRoot(document.getElementById('root')).render(<App/>);",
  `let tries=0; const timer=setInterval(()=>{
    const strips=[...document.querySelectorAll('[data-race-jersey-strip]')].filter(el=>el.title==='Test club'||el.title==='NC club');
    if(document.body.dataset.kitResolved!=='yes'||strips.length!==2||!strips.every(el=>el.querySelector('img')?.naturalWidth>0)||strips.some(el=>el.querySelector('.z-10'))){if(++tries<60)return;clearInterval(timer);document.body.dataset.result='images-not-ready';return}
    const ok=strips.every(el=>{
      const shade=getComputedStyle(el.querySelector('[data-race-jersey-artwork="shade"]'));
      const fade=getComputedStyle(el.querySelector('[data-race-jersey-artwork="fade"]'));
      const img=getComputedStyle(el.querySelector('img'));
      return shade.backgroundImage.includes('linear-gradient') && shade.backgroundColor==='rgba(0, 0, 0, 0)' &&
      fade.backgroundImage.includes('linear-gradient') && fade.backgroundColor==='rgba(0, 0, 0, 0)' &&
      parseFloat(fade.width)>0 && parseFloat(fade.width)<el.clientWidth/2 &&
      img.objectFit==='contain' && img.transform!=='none'
    });
    strips[0].click();
    const normal=getComputedStyle(document.getElementById('normal'));
    const missing=[...document.querySelectorAll('[title="Missing kit"]')].find(el=>el.tagName==='BUTTON');
    const fallback=!!missing&&(missing.querySelector('.z-10')?.textContent.includes('Missing kit')||missing.querySelector('img')?.getAttribute('src')===url||(!missing.querySelector('img')&&missing.textContent.includes('Missing kit')));
    document.body.dataset.checks=JSON.stringify({artwork:ok,ordinarySurface:normal.backgroundImage,profile:document.body.dataset.profile,fallback,logoSeen});
    document.body.dataset.result=ok&&normal.backgroundImage==='none'&&document.body.dataset.profile==='club-a'&&fallback&&!logoSeen?'PASS':'FAIL';
    clearInterval(timer)
  },100);`
].join('\n')
const bundle=buildSync({stdin:{contents:src,resolveDir:process.cwd(),loader:'tsx'},bundle:true,write:false,platform:'browser',define:{'process.env.NODE_ENV':'"production"'}}).outputFiles[0].text
const dir=mkdtempSync(join(tmpdir(),'race-jersey-browser-'))
try {
  assert.ok(existsSync('dist/main.css'),'production stylesheet missing')
  writeFileSync(join(dir,'style.css'),readFileSync('dist/main.css'))
  writeFileSync(join(dir,'test.js'),bundle)
  writeFileSync(join(dir,'test.html'),'<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="style.css"><body><div id="root"></div><script src="test.js"></script></body>')
  const chrome=process.env.CHROME_BIN||['/usr/bin/google-chrome','/usr/bin/google-chrome-stable','/usr/bin/chromium','/usr/bin/chromium-browser'].find(existsSync)
  assert.ok(chrome,'Chromium is required for the jersey artwork browser test')
  const result=spawnSync(chrome,['--headless','--no-sandbox','--disable-dev-shm-usage','--disable-gpu','--virtual-time-budget=9000','--dump-dom','file://'+join(dir,'test.html')],{encoding:'utf8',timeout:45000,maxBuffer:4*1024*1024})
  assert.equal(result.status,0,result.stderr)
  assert.match(result.stdout,/data-result="PASS"/,result.stdout.slice(-6000))
  console.log('PASS: real browser displays loaded standard and NC jerseys, transparent gradients, neutral artwork fallback, no logo flash and normal flattened controls.')
} finally {rmSync(dir,{recursive:true,force:true})}
