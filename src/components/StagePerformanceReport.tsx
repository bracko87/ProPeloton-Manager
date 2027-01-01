import React from 'react';
type Row=Record<string,any>;
type Props={report:Row;oneDay?:boolean;t:(key:string)=>string;locale:string};
export default function StagePerformanceReport({report,oneDay=false,t,locale}:Props){
 const rows=(v:unknown):Row[]=>Array.isArray(v)?v:[];
 const fmt=new Intl.NumberFormat(locale,{maximumFractionDigits:2});
 const val=(v:unknown)=>v==null?t('unavailable'):typeof v==='number'?fmt.format(v):typeof v==='boolean'?t(v?'yes':'no'):String(v);
 const term=(v:unknown)=>{if(typeof v!=='string'||!v)return t('unavailable');const translated=t(v);return translated===v?v.replace(/_/g,' ').replace(/([a-z])([A-Z])/g,'$1 $2').replace(/^./, c=>c.toUpperCase()):translated;};
 const results=rows(report.results), tactics=rows(report.tactics);
 const name=(id:unknown)=>results.find(r=>r.rider_id===id)?.rider_name_snapshot??t('unavailable');
 const statuses=['effective','partially_effective','ineffective','not_executed','not_assessable'];
 const section=(key:string,children:React.ReactNode)=><section className="rounded-lg border border-border bg-card p-4 space-y-3"><h3 className="font-semibold text-lg">{key==='commentary'?t('commentary'):t(key)}</h3>{children}</section>;
 const table=(data:Row[],fields:string[])=><div className="overflow-x-auto"><table className="w-full text-sm text-left"><thead><tr>{fields.map(f=><th key={f} className="p-2 border-b">{term(f)}</th>)}</tr></thead><tbody>{data.map((r,i)=><tr key={i} className="border-b">{fields.map(f=><td key={f} className="p-2">{f==='riderId'||f==='rider_id'?name(r[f]):val(r[f])}</td>)}</tr>)}</tbody></table>{!data.length&&<p className="text-muted-foreground">{t('unavailable')}</p>}</div>;
 return <article className="space-y-4">
 <header><h2 className="text-2xl font-bold">{t(oneDay?'raceReport':'stageReport')}</h2><p className="text-sm text-muted-foreground">{t('evidenceNotice')}</p></header>
 {section('teamSummary',<div className="grid grid-cols-2 md:grid-cols-4 gap-3">{[
 {label:t('rank'),value:results.filter(r=>typeof r.rank==='number'&&r.rank>0).sort((a,b)=>a.rank-b.rank)[0]?.rank,detail:results.filter(r=>typeof r.rank==='number'&&r.rank>0).sort((a,b)=>a.rank-b.rank)[0]?.rider_name_snapshot},
 {label:t('riderResults'),value:results.length,detail:undefined},
 {label:t('finish_points'),value:results.length>0&&results.every(r=>typeof r.finish_points==='number')?results.reduce((n,r)=>n+r.finish_points,0):null},
 {label:t('incidents'),value:report.incidentEvidenceAvailable===true?rows(report.incidents).length:null}
 ].map((item,i)=><div key={i} className="rounded-xl border border-slate-200 bg-slate-50 p-4 text-slate-900"><div className="text-xs font-semibold uppercase tracking-wide text-slate-600">{item.label}</div><div className="mt-2 text-2xl font-bold">{val(item.value)}</div>{item.detail&&<div className="text-sm">{item.detail}</div>}</div>)}</div>)}
 {tactics.length>0&&section('tacticalAnalysis',<div className="grid grid-cols-2 md:grid-cols-5 gap-2">{statuses.map((status,i)=><div key={status} className={'rounded-xl border-t-4 p-3 bg-slate-50 text-slate-900 '+['border-green-500','border-amber-400','border-red-500','border-slate-400','border-slate-300'][i]}><div className="text-xl font-semibold">{tactics.filter(r=>r.status===status).length} / {tactics.length}</div><div className="text-sm">{term(status)}</div></div>)}</div>)}
 {section('riderResults',table(results.map(r=>({...r,status:term(r.status)})),['rider_id','rank','status','gap_seconds','finish_points','sprint_points','mountain_points']))}
 {tactics.length>0&&section('tacticalAnalysis',table(tactics.map(r=>({...r,status:term(r.status),reason:term(r.reason),savedCommand:r.savedCommand?term(r.savedCommand):null,resolvedCommand:r.resolvedCommand?term(r.resolvedCommand):null})),['riderId','phaseNumber','savedCommand','resolvedCommand','status','reason']))}
 {rows(report.commentary).length>0&&section('commentary',<div className="space-y-2">{rows(report.commentary).slice().sort((a,b)=>Number(a.event_order)-Number(b.event_order)).map((event,i)=><div key={i} className="rounded-xl border-l-4 border-yellow-400 bg-slate-50 p-3 text-slate-900"><div className="text-xs font-semibold text-slate-500">{event.km_marker==null?'':`${val(event.km_marker)} km`}</div><p className="font-semibold">{val(event.title)}</p><p className="text-sm">{val(event.description)}</p></div>)}{!rows(report.commentary).length&&<p>{t('unavailable')}</p>}</div>)}
 {rows(report.recovery).length>0&&section('recovery',table(rows(report.recovery),['riderId','startEnergy','finishEnergy','energySpent','fatigueBefore','fatigueAfterStage','estimatedDaysToFullRecovery']))}
 {rows(report.energy).some(r=>rows(r.observations).length>0)&&section('phaseEnergy',table(rows(report.energy).flatMap(r=>rows(r.observations).map(o=>({riderId:r.riderId,phaseNumber:r.phaseNumber,observation:term(o.code),value:o.value}))),['riderId','phaseNumber','observation','value']))}
 {rows(report.objectives).some(r=>rows(r.observations).length>0)&&section('raceObjectives',table(rows(report.objectives).flatMap(r=>rows(r.observations).map(o=>({riderId:r.riderId,phaseNumber:r.phaseNumber,observation:term(o.code),value:o.value}))),['riderId','phaseNumber','observation','value']))}
 {rows(report.resources).length>0&&section('resources',<>{rows(report.resources).map((r,i)=><dl key={i} className="grid grid-cols-2 gap-2 text-sm">{Object.entries(r).filter(([,v])=>v!=null).map(([k,v])=><React.Fragment key={k}><dt>{term(k)}</dt><dd>{val(v)}</dd></React.Fragment>)}</dl>)}{!rows(report.resources).length&&t('unavailable')}</>)}
 {report.incidentEvidenceAvailable===true&&rows(report.incidents).length===0?section('incidents',<p className="text-sm font-semibold">0</p>):rows(report.incidents).length>0&&section('incidents',table(rows(report.incidents).map(r=>({...r,incident_type:term(r.incident_type),incident_severity:term(r.incident_severity)})),['rider_id','incident_type','incident_severity','km_marker','time_loss_seconds','caused_dnf']))}
 {rows(report.recommendations).length>0&&section('recommendations',<>{rows(report.recommendations).map((r,i)=><div key={i} className="border-l-2 pl-3"><p className="font-medium">{term(r.code)}</p>{r.riderId&&<p className="text-sm">{name(r.riderId)}</p>}</div>)}{!rows(report.recommendations).length&&t('noRecommendations')}</>)}
 </article>;
}
