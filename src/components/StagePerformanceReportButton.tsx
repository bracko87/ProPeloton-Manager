import React,{useState,useEffect,useRef} from 'react';
import {supabase} from '../lib/supabase';
import StagePerformanceReport from './StagePerformanceReport';
type Props={stageId:string;teamId:string;oneDay:boolean;t:(key:string)=>string;locale:string;autoOpen?:boolean};
export default function StagePerformanceReportButton({stageId,teamId,oneDay,t,locale,autoOpen=false}:Props){
 const [state,setState]=useState<'idle'|'loading'|'ready'|'unavailable'|'error'>('idle');
 const [report,setReport]=useState<Record<string,unknown>|null>(null);
 const autoOpened=useRef(false);
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;void open();}},[autoOpen]);
 async function open(){
 if(state==='loading')return;
 if(state==='ready'){setReport(null);setState('idle');return;}
 setState('loading');
 try{
 const {data,error}=await supabase.rpc('read_my_stage_report_v1',{p_stage_id:stageId,p_team_id:teamId});
 if(error)throw error;
 if(data?.status==='ready'&&data.report?.teamId===teamId&&data.report?.reportVersion===1){setReport(data.report);setState('ready');}
 else{setReport(null);setState('unavailable');}
 }catch{setReport(null);setState('error');}
 }
 return <div className="space-y-3">
 <button type="button" disabled={state==='loading'} onClick={open} className="rounded-lg bg-primary text-primary-foreground px-4 py-2 font-medium disabled:opacity-50">
 {t(state==='loading'?'loading':state==='ready'?'closeReport':oneDay?'raceReport':'stageReport')}
 </button>
 <div role="status">{state==='unavailable'?t('reportUnavailable'):state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale}/>}
 </div>;
}
