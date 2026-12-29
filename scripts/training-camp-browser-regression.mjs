import assert from 'node:assert/strict'
import { readFileSync, existsSync, mkdtempSync, rmSync } from 'node:fs'
import { createServer } from 'node:http'
import { spawn } from 'node:child_process'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { build } from 'esbuild'

const source = readFileSync(new URL('../src/pages/dashboard/Training.tsx', import.meta.url), 'utf8').replace(/\r\n/g, '\n')
const begin = source.indexOf('  useEffect(() => {\n    let cancelled = false\n    setValidatedQuoteKey(null)')
const marker = '  }, [quoteKey, bookingLoading, isCancellingCamp])'
const end = source.indexOf(marker, begin)
assert(begin >= 0 && end > begin, 'Training preview effect not found')
const effect = source.slice(begin, end + marker.length)
const gate = source.slice(source.indexOf('  const canSubmitBooking ='), source.indexOf('  const currentCampParticipants'))
assert(gate.includes('validatedQuoteKey === quoteKey'))
const fixture = `
import React, {useEffect,useRef,useState} from 'react'
import {createRoot} from 'react-dom/client'
import {campPreviewKey,createCampPreviewQueue,settleCampPreview} from './src/pages/dashboard/training/campPreviewGuard'
const sleep=ms=>new Promise(r=>setTimeout(r,ms))
let calls=[],pending=[],active=0,maxActive=0,state,update,checks=[]
const supabase={rpc(name,args){calls.push([name,args]);active++;maxActive=Math.max(maxActive,active);return new Promise((resolve,reject)=>pending.push({resolve:x=>{active--;resolve(x)},reject:x=>{active--;reject(x)}}))}}
const PAST_TRAINING_CAMP_ERROR='past',toArray=x=>x??[]
function Fixture(){
 const [inputs,setInputs]=useState({id:null,bookingLoading:false,isCancellingCamp:false,hasSelectedOverlapBlockedRider:false})
 update=setInputs
 const {id,bookingLoading,isCancellingCamp,hasSelectedOverlapBlockedRider}=inputs
 const isSelectedStartDateInPast=false,isBookingAllowedWithAvailableRiders=false
 const quoteKey=id===null?null:campPreviewKey({id},0)
 const previewArgs={id}
 const previewQueue=useRef(createCampPreviewQueue())
 const [quote,setQuote]=useState(null),[validation,setValidation]=useState(null),[validatedQuoteKey,setValidatedQuoteKey]=useState(null),[quoteLoading,setQuoteLoading]=useState(false),[error,setError]=useState(null),[overlapBlockedRiders,setOverlapBlockedRiders]=useState([])
 ${gate}
 ${effect}
 state={quote,validation,validatedQuoteKey,quoteLoading,error,overlapBlockedRiders,canSubmitBooking}
 return <button id="booking" disabled={!canSubmitBooking}>Book camp</button>
}
function check(condition,label){if(!condition)throw Error(label);checks.push(label)}
async function change(id,extra={}){update({id,bookingLoading:false,isCancellingCamp:false,hasSelectedOverlapBlockedRider:false,...extra});await sleep(40)}
async function waitFor(test){for(let i=0;i<100;i++){if(test())return;await sleep(25)}throw Error('Timed out waiting for expected state')}
function finish(id,blocked=[]){const [a,b]=pending.splice(0,2);a.resolve({data:[{id}]});b.resolve({data:[{is_valid:true,blocked_riders:blocked}]})}
async function test(){
 createRoot(document.getElementById('root')).render(<Fixture/>)
 await waitFor(()=>!!state)
 await change('A');await waitFor(()=>calls.length===2)
 await change('B');await sleep(400);await change('C');await sleep(400)
 check(calls.length===2,'Only one in-flight request pair')
 finish('A');await waitFor(()=>calls.length===4)
 check(calls[2][1].id==='C'&&state.quote===null&&document.querySelector('#booking').disabled,'Stale responses and superseded selections suppressed')
 finish('C');await waitFor(()=>state.canSubmitBooking)
 check(state.quote.id==='C'&&!document.querySelector('#booking').disabled&&maxActive===2,'Latest quote enables booking; maximum two individual RPCs')
 await change('D');await waitFor(()=>calls.length===6)
 const [a,b]=pending.splice(0,2);a.reject(Error('timeout'))
 await change('E');await sleep(400)
 check(calls.length===6,'Failure cannot overlap remaining request')
 b.resolve({data:[]});await waitFor(()=>calls.length===8)
 finish('E');await waitFor(()=>state.canSubmitBooking)
 check(state.quote.id==='E','Queue recovers after failure')
 await change('F');await waitFor(()=>calls.length===10)
 pending.shift().resolve({error:Error('SQL timeout')});pending.shift().resolve({data:[]})
 await waitFor(()=>!state.quoteLoading)
 check(!state.canSubmitBooking&&state.error==='SQL timeout','SQL errors prevent booking')
 await change('G');await waitFor(()=>calls.length===12)
 finish('G',[{rider_id:'r1',status_code:'already_in_overlapping_camp'}]);await waitFor(()=>state.overlapBlockedRiders.length===1)
 await change('G',{hasSelectedOverlapBlockedRider:true})
 check(document.querySelector('#booking').disabled,'Overlapping rider prevents booking')
 await change('H');await change(null);await sleep(400)
 check(calls.length===12,'Leaving camp tab cancels debounced requests')
 await change('I');await waitFor(()=>calls.length===14)
 await change(null);finish('I');await sleep(80)
 check(state.quote===null&&!state.canSubmitBooking,'Leaving tab discards in-flight responses')
 await change('J',{bookingLoading:true});await sleep(400)
 await change('K',{isCancellingCamp:true});await sleep(400)
 check(calls.length===14,'Booking and cancellation suppress previews')
}
test().then(()=>fetch('/result',{method:'POST',body:JSON.stringify({ok:true,checks})})).catch(e=>fetch('/result',{method:'POST',body:JSON.stringify({ok:false,checks,error:e.stack})}))
`
const candidates = [process.env.CAMP_TEST_BROWSER,
  process.env['ProgramFiles(x86)'] && join(process.env['ProgramFiles(x86)'],'Microsoft','Edge','Application','msedge.exe'),
  process.env.ProgramFiles && join(process.env.ProgramFiles,'Microsoft','Edge','Application','msedge.exe'),
  process.env.ProgramFiles && join(process.env.ProgramFiles,'Google','Chrome','Application','chrome.exe'),
  process.env.LOCALAPPDATA && join(process.env.LOCALAPPDATA,'Google','Chrome','Application','chrome.exe'),
].filter(Boolean)
const browser = candidates.find(existsSync)
if (!browser) throw Error('Edge/Chrome not found. Set CAMP_TEST_BROWSER to its executable path.')
const bundle = await build({stdin:{contents:fixture,loader:'tsx',resolveDir:resolve('.')},bundle:true,write:false,platform:'browser',define:{'process.env.NODE_ENV':'"production"'}})
const profile=mkdtempSync(join(tmpdir(),'ppm-camp-browser-'))
let resolveResult, rejectResult
const result=new Promise((res,rej)=>{resolveResult=res;rejectResult=rej})
const server=createServer((req,res)=>{
 if(req.url==='/result'&&req.method==='POST'){
   let body='';req.on('data',x=>body+=x);req.on('end',()=>{res.end('ok');try{resolveResult(JSON.parse(body))}catch(e){rejectResult(e)}});return
 }
 if(req.url==='/bundle.js'){res.writeHead(200,{'Content-Type':'application/javascript'});res.end(bundle.outputFiles[0].text);return}
 res.writeHead(200,{'Content-Type':'text/html'});res.end('<!doctype html><meta charset="utf-8"><div id="root"></div><script src="/bundle.js"></script>')
})
await new Promise(r=>server.listen(0,'127.0.0.1',r))
const child=spawn(browser,['--headless=new','--disable-gpu','--disable-background-networking','--no-first-run','--disable-extensions','--no-default-browser-check','--user-data-dir='+profile,'http://127.0.0.1:'+server.address().port],{stdio:'ignore'})
child.on('error',rejectResult)
child.on('exit',code=>rejectResult(Error('Browser exited early: '+code)))
const timer=setTimeout(()=>rejectResult(Error('Browser test timed out')),30000)
try{
 const report=await result
 for(const check of report.checks)console.log('PASS '+check)
 assert(report.ok,report.error)
 console.log('PASS React browser regression with real Training preview effect and mocked RPCs; no production requests.')
}finally{
 clearTimeout(timer);child.kill();server.closeAllConnections();server.close();await new Promise(r=>setTimeout(r,500));try{rmSync(profile,{recursive:true,force:true})}catch{}
}
