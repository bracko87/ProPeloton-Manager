import React,{useState,useEffect,useRef} from 'react';
import {supabase} from '../lib/supabase';
import StagePerformanceReport from './StagePerformanceReport';
type Props={stageId:string;teamId:string;oneDay:boolean;t:(key:string)=>string;locale:string;autoOpen?:boolean;raceId?:string;ownRiders?:{id:string;name:string;country?:string|null}[]};
export default function StagePerformanceReportButton({stageId,teamId,oneDay,t,locale,autoOpen=false,raceId,ownRiders=[]}:Props){
 const [state,setState]=useState<'idle'|'loading'|'ready'|'unavailable'|'error'>('idle');
 const [report,setReport]=useState<Record<string,unknown>|null>(null);
 const autoOpened=useRef(false);
 useEffect(()=>{if(autoOpen&&!autoOpened.current){autoOpened.current=true;void open();}},[autoOpen]);
 async function open(){
 if(state==='loading')return;
 if(state==='ready'){setReport(null);setState('idle');return;}
 setState('loading');
 if(import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname) && import.meta.env.VITE_PPM_STAGE_REPORT_FIXTURE==='1' && raceId && ownRiders.length){
 try {
 const ids=new Map(ownRiders.map(r=>[r.id,r]));
 const response=await supabase.rpc('get_race_results_view_v1',{p_race_id:raceId,p_after_stage_id:stageId});
 if(response.error)throw response.error;
 const payload=Array.isArray(response.data)?response.data[0]:response.data;
 if(payload?.stage_id!==stageId||payload?.race_id!==raceId||!Array.isArray(payload.stage_results))throw Error('Historical results unavailable');
 const results=payload.stage_results.filter((r:Record<string,unknown>)=>typeof r.rider_id==='string'&&ids.has(r.rider_id)).map((r:Record<string,unknown>)=>({...r,rider_name_snapshot:ids.get(String(r.rider_id))?.name,country_code:ids.get(String(r.rider_id))?.country}));
 if(!results.length){setState('unavailable');return;}
 const historical:Record<string,unknown>={teamId,reportVersion:1,results};
 try {
 const events=await supabase.rpc('get_race_stage_report_v1',{p_stage_id:stageId});
 if(!events.error&&Array.isArray(events.data))historical.commentary=events.data.filter((e:Record<string,unknown>)=>e.stage_id===stageId&&(e.team_id===teamId||(typeof e.rider_id==='string'&&ids.has(e.rider_id)))).map((e:Record<string,unknown>)=>({title:e.title,description:e.description,km_marker:e.km_marker,event_order:e.event_order}));
 }catch{}
 setReport(historical);setState('ready');return;
 }catch{setState('error');return;}
 }

 try{
 const {data,error}=await supabase.rpc('read_my_stage_report_v1',{p_stage_id:stageId,p_team_id:teamId});
 if(error)throw error;
 if(data?.status==='ready'&&data.report?.teamId===teamId&&data.report?.reportVersion===1){setReport(data.report);setState('ready');
 const riderIds=new Set((Array.isArray(data.report.results)?data.report.results:[]).map((r:Record<string,unknown>)=>r.rider_id).filter((id:unknown)=>typeof id==='string'&&id));
 try {
 const events=await supabase.rpc('get_race_stage_report_v1',{p_stage_id:stageId});
 if(!events.error && Array.isArray(events.data)) {
 const commentary=events.data.filter((e:Record<string,unknown>)=>e.stage_id===stageId&&(e.team_id===teamId||riderIds.has(e.rider_id))).map((e:Record<string,unknown>)=>({title:e.title,description:e.description,km_marker:e.km_marker,event_order:e.event_order}));
 setReport(current=>current?{...current,commentary}:current);
 }
 } catch { /* Report remains usable when commentary is unavailable. */ }}
 else{setReport(null);setState('unavailable');}
 }catch{setReport(null);setState('error');}
 }
 return <div className="space-y-3">
 {(!autoOpen || state==='error' || state==='unavailable') && <button type="button" disabled={state==='loading'} onClick={open} className="w-full rounded-2xl bg-yellow-400 text-yellow-950 px-4 py-3 text-sm font-semibold hover:bg-yellow-300 disabled:opacity-50">
 {t(state==='loading'?'loading':state==='ready'?'closeReport':oneDay?'raceReport':'stageReport')}
 </button>}
 {autoOpen&&state==='loading'&&<div role="status">{t('loading')}</div>}
 <div role="status">{state==='unavailable'?t('reportUnavailable'):state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale}/>}
 </div>;
}
