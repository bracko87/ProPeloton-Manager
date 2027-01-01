import React,{useState,useEffect,useRef} from 'react';
import {supabase} from '../lib/supabase';
import StagePerformanceReport from './StagePerformanceReport';
type Props={stageId:string;teamId:string;oneDay:boolean;t:(key:string)=>string;locale:string;autoOpen?:boolean;raceId?:string};
export default function StagePerformanceReportButton({stageId,teamId,oneDay,t,locale,autoOpen=false,raceId}:Props){
 const [state,setState]=useState<'idle'|'loading'|'ready'|'unavailable'|'error'>('idle');
 const [report,setReport]=useState<Record<string,unknown>|null>(null);
 const autoOpened=useRef(false);
 const localReview=import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname) && import.meta.env.VITE_PPM_STAGE_REPORT_FIXTURE==='1';
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;if(!localReview)void open();}},[autoOpen,localReview]);
 async function attachCommentary(value:Record<string,unknown>){
   const riderIds=new Set((Array.isArray(value.results)?value.results:[]).map((r:Record<string,unknown>)=>r.rider_id));
   try{
     const events=await supabase.rpc('get_race_stage_report_v1',{p_stage_id:stageId});
     if(!events.error && Array.isArray(events.data)){
       const commentary=events.data.filter((e:Record<string,unknown>)=>e.stage_id===stageId&&(e.team_id===teamId||riderIds.has(e.rider_id))).map((e:Record<string,unknown>)=>({title:e.title,description:e.description,km_marker:e.km_marker,event_order:e.event_order}));
       setReport(current=>current===value?{...current,commentary}:current);
     }
   }catch{}
 }
 async function loadLocal(file:File){
   if(!localReview)return;
   setState('loading');setReport(null);
   try{
     if(file.size>2_000_000)throw Error('file_too_large');
     const data=JSON.parse(await file.text());
     const value=data.report;
     if(data.stageId!==stageId||data.raceId!==raceId||value?.teamId!==teamId||value?.reportVersion!==1||!Array.isArray(value.results)||!value.results.length)throw Error('report_mismatch');
     setReport(value);setState('ready');void attachCommentary(value);
   }catch{setState('error');}
 }
 async function open(){
   if(state==='loading')return;
   if(state==='ready'){setReport(null);setState('idle');return;}
   setState('loading');
   try{
     const {data,error}=await supabase.rpc('read_my_stage_report_v1',{p_stage_id:stageId,p_team_id:teamId});
     if(error)throw error;
     if(data?.status==='ready'&&data.report?.teamId===teamId&&data.report?.reportVersion===1){setReport(data.report);setState('ready');void attachCommentary(data.report);}
     else{setReport(null);setState('unavailable');}
   }catch{setReport(null);setState('error');}
 }
 return <div className="space-y-3">
 {localReview&&<div className="rounded-xl border border-yellow-300 bg-yellow-50 p-4 text-slate-900"><label className="block text-sm font-semibold">Local review — load your recorded race report<input type="file" accept="application/json,.json" className="mt-2 block w-full text-sm" onChange={event=>{const file=event.target.files?.[0];if(file)void loadLocal(file);}} /></label>{state==='error'&&<p role="alert" className="mt-2 text-sm text-red-700">This file does not match the selected race, stage and team or could not be opened.</p>}</div>}
 {!localReview&&(!autoOpen||state==='error'||state==='unavailable')&&<button type="button" disabled={state==='loading'} onClick={open} className="w-full rounded-2xl bg-yellow-400 text-yellow-950 px-4 py-3 text-sm font-semibold hover:bg-yellow-300 disabled:opacity-50">{t(state==='loading'?'loading':state==='ready'?'closeReport':oneDay?'raceReport':'stageReport')}</button>}
 <div role="status">{state==='loading'?t('loading'):!localReview&&state==='unavailable'?t('reportUnavailable'):!localReview&&state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale}/>}
 </div>;
}
