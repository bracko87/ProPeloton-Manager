import assert from 'node:assert/strict'
import { readFileSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { build } from 'esbuild'
import { JSDOM } from 'jsdom'

const source=readFileSync('src/pages/dashboard/RaceDetailPage.tsx','utf8')
const start=source.indexOf('type StageReplayAvailability =')
const end=source.indexOf('type SimpleReplayStandingSource =',start)
assert.ok(start>=0&&end>start,'Actual card source not found')
assert.ok(source.includes('key={`${race?.id ?? \'\'}:${selectedStage?.id ?? \'\'}`}'),'Missing race/stage remount')
assert.ok(source.includes("if (nextAuthoritativePayload?.access_required === true)"),'Missing direct replay denial handling')
const dir=mkdtempSync(join(process.cwd(),'.pol-replay-test-'))
const entry=join(dir,'card.tsx'), bundle=join(dir,'card.mjs')
const helper=readFileSync('src/lib/raceReplayEntitlement.ts','utf8')
const dom=new JSDOM('<!doctype html><div id="root"></div>',{url:'http://localhost/'})
globalThis.window=dom.window
globalThis.document=dom.window.document
Object.defineProperty(globalThis,'navigator',{value:dom.window.navigator,configurable:true})
globalThis.CustomEvent=dom.window.CustomEvent
globalThis.IS_REACT_ACT_ENVIRONMENT=true
// No live database, account, coins, or network. Render the exact application
// card and the same entitlement helper using real React DOM in a test DOM.
globalThis.fetch=()=>{throw Error('Network forbidden in replay regression')}
let calls=[], responses={}, opens=[]
globalThis.__polReplayRpc=async (name,args)=>{
  calls.push({name,args})
  const result=responses[name]
  if(typeof result==='function')return result(args)
  if(!result)throw Error('Unexpected RPC '+name)
  return result
}
const prefix=`import React, {useEffect,useState} from 'react'
const useTranslation=()=>({t:(key:string)=>key})
const supabase={rpc:(name:string,args:any)=>(globalThis as any).__polReplayRpc(name,args)}
const isStageWeatherCanceled=(stage:any)=>Boolean(stage?.canceled)
const formatReplayGameDateTimeLabel=(value:any)=>value
const WeatherCancellationNotice=()=>null
type Race=any; type RaceStage=any;
`
try{
  writeFileSync(entry,prefix+helper+'\n'+source.slice(start,end)+'\nexport {StageReplayAccessCard};')
  await build({entryPoints:[entry],outfile:bundle,bundle:true,platform:'node',format:'esm',external:['react'],logLevel:'error'})
  const {default:React,act}=await import('react')
  const {createRoot}=await import('react-dom/client')
  const {StageReplayAccessCard}=await import(pathToFileURL(bundle).href)
  const root=createRoot(document.getElementById('root'))
  const status='get_authorized_race_stage_replay_payload_v1'
  const coins='get_race_replay_coin_access_v1'
  const buy='purchase_race_replay_access_v1'
  const rpc=data=>({data,error:null})
  const available=required=>rpc({status:'available',access_required:required})
  const access=(id,allowed,extra={})=>rpc({race_id:id,coin_cost:allowed?0:2,coin_balance:40,has_coin_unlock:false,has_premium_access:false,has_replay_access:allowed,...extra})
  const buttons=()=>Array.from(document.querySelectorAll('button'))
  const find=key=>buttons().find(b=>b.textContent===key)
  const watch=()=>find('replay.watch')
  const unlock=()=>find('replay.unlockReplay')
  const render=async(id='race-a',stage={id:'stage-a'})=>act(async()=>{root.render(React.createElement(StageReplayAccessCard,{key:id+':'+stage.id,race:{id,name:id},stage,onOpenReplay:s=>opens.push(s.id)}))})
  const clear=async()=>{await act(async()=>root.render(null));calls=[];opens=[]}
  const click=async button=>{assert.ok(button&&!button.disabled,'Button unavailable');await act(async()=>button.click())}
  const free=async(label,lookup)=>{
    await clear();responses={[status]:available(false),[coins]:lookup}
    await render()
    assert.ok(watch()&&!watch().disabled,label);assert.equal(unlock(),undefined,label)
    await click(watch());assert.deepEqual(opens,['stage-a'])
    assert.equal(calls.filter(c=>c.name===buy).length,0)
    console.log('PASS',label)
  }
  await free('non-Premium own race',access('race-a',true,{has_team_access:true}))
  await free('non-Premium own race even when coin lookup errors',{data:null,error:{message:'unavailable'}})
  await free('non-Premium own race even when coin lookup rejects',()=>Promise.reject(Error('offline')))
  await free('national entitlement',access('race-a',true,{has_national_access:true}))
  await free('Premium',access('race-a',true,{has_premium_access:true}))
  await free('previous coin unlock',access('race-a',true,{has_coin_unlock:true,coin_cost:2}))
  await clear();responses={[status]:available(true),[coins]:access('race-a',false),[buy]:access('race-a',true,{has_coin_unlock:true,coin_cost:2})}
  await render();assert.ok(unlock()&&!unlock().disabled);assert.equal(watch(),undefined)
  await click(unlock());assert.ok(watch()&&!watch().disabled);assert.equal(unlock(),undefined)
  await click(watch());assert.equal(calls.filter(c=>c.name===buy).length,1);console.log('PASS unrelated race requires explicit purchase')
  await clear();responses={[status]:available(true),[coins]:access('race-a',false,{coin_balance:0})}
  await render();assert.ok(unlock()?.disabled);console.log('PASS insufficient coins')
  await clear();responses={[status]:available(true),[coins]:{data:null,error:{message:'unavailable'}}}
  await render();assert.equal(unlock(),undefined);assert.equal(watch(),undefined);console.log('PASS lookup failure never offers speculative purchase')
  await clear();responses={[status]:available(true),[coins]:rpc({race_id:'race-a',coin_cost:2,coin_balance:40})}
  await render();assert.equal(unlock(),undefined);assert.equal(watch(),undefined);console.log('PASS malformed entitlement fails closed')
  await clear();responses={[status]:rpc({status:'not_open'}),[coins]:access('race-a',true)}
  await render();assert.equal(watch(),undefined);assert.equal(unlock(),undefined);console.log('PASS replay not open')
  await clear();responses={[status]:rpc({status:'not_available',reason:'replay_archived'}),[coins]:access('race-a',true)}
  await render();assert.equal(watch(),undefined);assert.equal(unlock(),undefined);console.log('PASS archived replay')
  await clear();responses={[status]:available(false),[coins]:access('race-a',true)}
  await render();assert.ok(watch());responses={[status]:available(true),[coins]:access('race-b',false)}
  await render('race-b',{id:'stage-b'});assert.equal(watch(),undefined);assert.ok(unlock());console.log('PASS race navigation cannot reuse stale free access')
  await clear();responses={[status]:available(false),[coins]:access('race-a',true)}
  await render();assert.ok(watch());responses={[status]:rpc({status:'not_open'}),[coins]:access('race-a',true)}
  await render('race-a',{id:'stage-b'});assert.equal(watch(),undefined);console.log('PASS stage navigation cannot reuse stale availability')
  await act(async()=>root.unmount())
}finally{dom.window.close();rmSync(dir,{recursive:true,force:true});delete globalThis.__polReplayRpc}
