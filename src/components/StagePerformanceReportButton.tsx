import React,{useState,useEffect,useRef} from 'react';
import {supabase} from '../lib/supabase';
import StagePerformanceReport from './StagePerformanceReport';
type Props={stageId:string;teamId:string;oneDay:boolean;t:(key:string)=>string;locale:string;autoOpen?:boolean;raceId?:string};
type Report=Record<string,unknown>;
export default function StagePerformanceReportButton({stageId,teamId,oneDay,t,locale,autoOpen=false}:Props){
 const [state,setState]=useState<'idle'|'loading'|'ready'|'unavailable'|'error'>('idle');
 const [report,setReport]=useState<Report|null>(null);
 const inFlight=useRef(false);
 const autoOpened=useRef(false);
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;void open();}},[autoOpen]);
 async function open(){
   if(inFlight.current)return;
   if(state==='ready'){setReport(null);setState('idle');return;}
   inFlight.current=true;setState('loading');
   try{
     const {data,error}=await supabase.rpc('read_my_stage_report_v1',{p_stage_id:stageId,p_team_id:teamId});
     if(error)throw error;
     if(data?.status==='ready'&&data.report?.teamId===teamId&&data.report?.reportVersion===1&&Array.isArray(data.report.results)&&data.report.results.length){
       setReport(data.report);setState('ready');
     }else{setReport(null);setState('unavailable');}
   }catch{setReport(null);setState('error');}
   finally{inFlight.current=false;}
 }
 return <div className="space-y-3">
 {(!autoOpen||state==='error'||state==='unavailable')&&<button type="button" disabled={state==='loading'} onClick={open} className="w-full rounded-xl bg-yellow-400 text-yellow-950 px-4 py-3 text-sm font-semibold hover:bg-yellow-300 disabled:opacity-50">{t(state==='loading'?'loading':state==='ready'?'closeReport':oneDay?'raceReport':'stageReport')}</button>}
 <div role="status">{state==='loading'?t('loading'):state==='unavailable'?t('reportUnavailable'):state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale}/>}
 </div>;
}
