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
 if(import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname) && (import.meta.env.VITE_PPM_STAGE_REPORT_FIXTURE==='1' || new URLSearchParams(window.location.search).get('stageReportTest')==='1' || new URLSearchParams(window.location.hash.split('?')[1] || '').get('stageReportTest')==='1')){
 const results=Array.from({length:8},(_,i)=>({rider_id:String(i),rider_name_snapshot:`Sample rider ${i+1}`,rank:i*9+4,status:'finished',gap_seconds:i*45,finish_points:i===0?12:0}));
 setReport({teamId,reportVersion:1,results,tactics:results.map((r,i)=>({riderId:r.rider_id,phaseNumber:2,savedCommand:'attack',resolvedCommand:'attack',status:i===0?'effective':'ineffective',reason:i===0?'successful_attack_recorded':'recorded_attempts_failed'})),recovery:results.map(r=>({riderId:r.rider_id,startEnergy:100,finishEnergy:42,energySpent:58,fatigueBefore:12,fatigueAfterStage:38,estimatedDaysToFullRecovery:3})),resources:[{staffSupportPoints:3,supplyEnergySavingPct:2}],commentary:[{title:'Sample rider 1',description:'Fictional preview: attack recorded during phase 2.',km_marker:45,event_order:1}],recommendations:[{code:'review_recovery_before_next_race',riderId:'0'}]});setState('ready');return;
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
