import React,{useState,useEffect,useRef} from 'react';
import {supabase} from '../lib/supabase';
import StagePerformanceReport from './StagePerformanceReport';
type Props={stageId:string;teamId:string;oneDay:boolean;t:(key:string)=>string;locale:string;autoOpen?:boolean;raceId?:string;renderRiderCountry?:(riderId:string)=>React.ReactNode};
declare const __PPM_STAGE_REPORT_LOCAL_CLICK__:boolean;
type Report=Record<string,unknown>;
type Access={status:string;coinCost?:number;report?:Report};
const isReady=(a:any,teamId:string):a is {status:'ready';report:Report}=>a?.status==='ready'&&a.report?.teamId===teamId&&a.report?.reportVersion===1&&Array.isArray(a.report.results)&&a.report.results.length>0;
const args=(stageId:string,teamId:string)=>({p_stage_id:stageId,p_team_id:teamId});
async function getAccess(stageId:string,teamId:string):Promise<Access>{
 const {data,error}=await supabase.rpc('get_my_stage_report_access_v2',args(stageId,teamId));
 if(!error)return data??{status:'unavailable'};
 // Only the explicitly approved legacy cache pilot is available before rollout.
 // Missing RPC is not permission to generate or charge.
 if(error.code!=='PGRST202'&&error.code!=='42883')throw error;
 const legacy=await supabase.rpc('read_my_stage_report_v1',args(stageId,teamId));
 if(legacy.error)throw legacy.error;
 return isReady(legacy.data,teamId)?legacy.data:{status:'unavailable'};
}
async function invokeClickWorker(stageId:string,teamId:string){
 if(__PPM_STAGE_REPORT_LOCAL_CLICK__&&['localhost','127.0.0.1'].includes(window.location.hostname)){
   const {data,error}=await supabase.auth.getSession();
   const token=data.session?.access_token;
   if(error||!token)return {error:error??new Error('missing_session'),data:null};
   try{
     const response=await fetch('http://127.0.0.1:8765/stage-report-click',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify({stageId,teamId})});
     return {error:response.ok?null:new Error('local_worker_unavailable'),data:await response.json()};
   }catch(error){return {error,data:null};}
 }
 return supabase.functions.invoke('stage-performance-report-click',{body:{stageId,teamId}});
}
export function StagePerformanceReportEntry({stageId,teamId,oneDay,t,onOpen}:Omit<Props,'locale'|'autoOpen'|'raceId'|'renderRiderCountry'>&{onOpen:()=>void}){
 const [access,setAccess]=useState<Access|null>(null);
 useEffect(()=>{
   let active=true;setAccess(null);
   void getAccess(stageId,teamId).then(a=>{if(active)setAccess(a)}).catch(()=>{if(active)setAccess(null)});
   return()=>{active=false};
 },[stageId,teamId]);
 if(!access||!['ready','generate','unlock','pending'].includes(access.status))return null;
 return <button type="button" className="w-full rounded-2xl bg-yellow-400 px-4 py-3 text-sm font-semibold text-yellow-950 hover:bg-yellow-300" onClick={onOpen}>
 {t(oneDay?'raceReport':'stageReport')}{access.coinCost===3?' · '+t('threeCoins'):''}
 </button>;
}
export default function StagePerformanceReportButton({stageId,teamId,oneDay,t,locale,autoOpen=false,renderRiderCountry}:Props){
 const [state,setState]=useState('idle');
 const [report,setReport]=useState<Report|null>(null);
 const [price,setPrice]=useState(0);
 const inFlight=useRef(false);
 const autoOpened=useRef(false);
 const accept=(a:Access)=>{
   if(isReady(a,teamId)){setReport(a.report);setState('ready');setPrice(0);}
   else{setReport(null);setState(a.status);setPrice(a.coinCost===3?3:0)}
 };
 async function request(confirm=false){
   const params={...args(stageId,teamId),p_confirm_coins:confirm};
   const {data,error}=await supabase.rpc('request_my_stage_report_v2',params);
   if(error)throw error;
   if(data?.status!=='pending'){accept(data??{status:'unavailable'});return;}
   // One explicitly requested, owner-scoped job per click. No polling or scheduler.
   const work=await invokeClickWorker(stageId,teamId);
   // Preserve the stored request, but do not disguise a failed connection or
   // evidence failure as a stabilization delay. Only the server admits work.
   if(work.error){accept(data);setState('worker_error');return;}
   const workStatus=work.data?.status;
   if(workStatus==='deferred'){accept(data);setState('deferred');return;}
   if(workStatus==='busy'||workStatus==='busy_or_invalid'){accept(data);setState('busy');return;}
   if(workStatus==='retry'){accept(data);setState('retry');return;}
   if(workStatus==='failed'){accept(data);setState('failed');return;}
   if(workStatus==='expired'||workStatus==='ineligible'||workStatus==='unavailable'){accept(data);setState('unavailable');return;}
   if(!['completed','idle','stale'].includes(workStatus)){accept(data);setState('worker_error');return;}
   // Recheck authoritative price and expiration. No charge until the report is stored.
   const result=await supabase.rpc('request_my_stage_report_v2',params);
   if(result.error)throw result.error;
   accept(result.data??{status:'unavailable'});
 }
 async function open(){
   if(inFlight.current)return;
   inFlight.current=true;setState('loading');
   try{
     const access=await getAccess(stageId,teamId);
     if(isReady(access,teamId)){accept(access);return;}
     if(access.status==='pending'||((access.status==='generate'||access.status==='ready')&&access.coinCost===0))await request(false);
     else accept(access);
   }catch{setState('error');setReport(null)}finally{inFlight.current=false;}
 }
 async function confirm(){
   if(inFlight.current)return;
   inFlight.current=true;setState('loading');
   try{await request(true)}catch{setState('error')}finally{inFlight.current=false;}
 }
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;void open();}},[autoOpen]);
 const paid=price===3&&['generate','unlock','confirmation_required'].includes(state);
 const canRetry=['idle','error','pending','busy','deferred','retry','worker_error','payment_unavailable'].includes(state);
 return <div className="w-full space-y-3">
 {paid&&<div className="rounded-xl border border-yellow-200 bg-yellow-50 p-4 text-slate-900">
 <p className="text-sm">{t('coinUnlockNotice')}</p>
 <button type="button" onClick={confirm} className="mt-3 rounded-xl bg-yellow-400 px-5 py-3 font-semibold">{t(state==='generate'?'generateReport':'unlockReport')} · {t('threeCoins')}</button>
 </div>}
 {canRetry&&<button type="button" onClick={open} className="rounded-xl bg-yellow-400 px-5 py-3 font-semibold text-yellow-950">{t(['pending','busy','deferred','retry','worker_error'].includes(state)?'checkReport':oneDay?'raceReport':'stageReport')}</button>}
 <div role="status">{state==='loading'?t('loading'):state==='pending'?t('reportQueued'):state==='deferred'?t('reportDeferred'):state==='busy'?t('reportBusy'):state==='retry'?t('reportRetry'):state==='worker_error'?t('reportWorkerError'):state==='failed'?t('reportFailed'):state==='unavailable'?t('reportUnavailable'):state==='payment_unavailable'?t('paymentUnavailable'):state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale} renderRiderCountry={renderRiderCountry}/>}
 </div>;
}

