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
 if(import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname)){
 const results=Array.from({length:8},(_,i)=>({rider_id:String(i),rider_name_snapshot:`Sample rider ${i+1}`,rank:i*9+4,status:'finished',gap_seconds:i*45,finish_points:i===0?12:0}));
 setReport({teamId,reportVersion:1,results,tactics:results.map((r,i)=>({riderId:r.rider_id,phaseNumber:2,savedCommand:'attack',resolvedCommand:'attack',status:i===0?'effective':'ineffective',reason:i===0?'successful_attack_recorded':'recorded_attempts_failed'})),recovery:results.map(r=>({riderId:r.rider_id,startEnergy:100,finishEnergy:42,energySpent:58,fatigueBefore:12,fatigueAfterStage:38,estimatedDaysToFullRecovery:3})),resources:[{staffSupportPoints:3,supplyEnergySavingPct:2}],recommendations:[{code:'review_recovery_before_next_race',riderId:'0'}]});setState('ready');return;
 }
 try{
 const {data,error}=await supabase.rpc('read_my_stage_report_v1',{p_stage_id:stageId,p_team_id:teamId});
 if(error)throw error;
 if(data?.status==='ready'&&data.report?.teamId===teamId&&data.report?.reportVersion===1){setReport(data.report);setState('ready');}
 else{setReport(null);setState('unavailable');}
 }catch{setReport(null);setState('error');}
 }
 return <div className="space-y-3">
 <button type="button" disabled={state==='loading'} onClick={open} className="w-full rounded-lg bg-primary text-primary-foreground px-4 py-2 font-medium disabled:opacity-50">
 {t(state==='loading'?'loading':state==='ready'?'closeReport':oneDay?'raceReport':'stageReport')}
 </button>
 <div role="status">{state==='unavailable'?t('reportUnavailable'):state==='error'?t('reportError'):null}</div>
 {state==='ready'&&report&&<div className="fixed inset-0 z-50 overflow-y-auto bg-black/50 p-4" role="dialog" aria-modal="true"><div className="mx-auto max-w-6xl rounded-lg bg-card text-card-foreground p-5 shadow-xl"><button type="button" className="mb-4 rounded border px-4 py-2" onClick={()=>{setReport(null);setState('idle')}}>{t('closeReport')}</button>{import.meta.env.DEV && ['localhost','127.0.0.1'].includes(window.location.hostname)&&<p className="mb-4 text-sm">Local test — fictional report data</p>}<StagePerformanceReport report={report} oneDay={oneDay} t={t} locale={locale}/></div></div>}
 </div>;
}
