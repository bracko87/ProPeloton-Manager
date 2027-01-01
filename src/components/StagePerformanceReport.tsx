import React from 'react';
type Row=Record<string,any>;
type Props={report:Row;oneDay?:boolean;t:(key:string)=>string;locale:string;renderRiderCountry?:(riderId:string)=>React.ReactNode};
const list=(v:unknown):Row[]=>Array.isArray(v)?v:[];
const tone:Record<string,string>={
 effective:'bg-emerald-50 text-emerald-800 border-emerald-200',
 partially_effective:'bg-amber-50 text-amber-800 border-amber-200',
 ineffective:'bg-red-50 text-red-800 border-red-200',
 not_executed:'bg-slate-100 text-slate-700 border-slate-200',
 not_assessable:'bg-slate-100 text-slate-700 border-slate-200'
};
export default function StagePerformanceReport({report,oneDay=false,t,locale,renderRiderCountry}:Props){
 const fmt=new Intl.NumberFormat(locale,{maximumFractionDigits:1});
 const term=(v:unknown)=>{if(typeof v!=='string'||!v)return '';const q=t(v);return q===v?v.replace(/_/g,' ').replace(/([a-z])([A-Z])/g,'$1 $2').replace(/^./, c=>c.toUpperCase()):q;};
 const val=(v:unknown)=>v==null?'—':typeof v==='number'?fmt.format(v):typeof v==='boolean'?t(v?'yes':'no'):String(v);
 const results=list(report.results).slice().sort((a,b)=>(a.rank??Infinity)-(b.rank??Infinity));
 const tactics=list(report.tactics),recovery=list(report.recovery),commands=list(report.commands);
 const incidents=list(report.incidents),resources=list(report.resources),recommendations=list(report.recommendations);
 const section=(title:string,body:React.ReactNode)=><section className="rounded-2xl border border-slate-200 bg-white text-slate-900 p-4 sm:p-5 space-y-3"><h3 className="text-lg font-bold text-slate-900">{term(title)}</h3>{body}</section>;
 const metric=(label:string,value:unknown)=><div className="min-w-0"><dt className="text-xs font-medium text-slate-500">{term(label)}</dt><dd className="mt-1 text-lg font-bold tabular-nums text-slate-900">{val(value)}</dd></div>;
 const leader=results.find(r=>Number.isFinite(r.rank)&&r.rank>0);
 const points=(key:string)=>results.length&&results.every(r=>typeof r[key]==='number')?results.reduce((n,r)=>n+r[key],0):null;
 const finished=results.filter(r=>r.status==='finished').length;
 const observed=(data:Row[])=>data.flatMap(r=>list(r.observations).filter(o=>!['objective_energy_cost','cost_above_baseline'].includes(o.code)).map(o=>({...o,phaseNumber:r.phaseNumber})));
 return <article className="w-full min-w-0 space-y-5">
 <div className="flex flex-wrap items-end justify-between gap-2"><h2 className="text-2xl font-bold">{t(oneDay?'raceReport':'stageReport')}</h2><p className="text-xs text-muted-foreground">{t('evidenceNotice')}</p></div>
 {report.evidenceSource==='official_stage_rows_v1'&&<p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-sm text-slate-700">{t('lightweightEvidenceNotice')}</p>}
 {section('teamSummary',<dl className="grid grid-cols-2 gap-4 md:grid-cols-3 xl:grid-cols-[minmax(0,2.4fr)_repeat(5,minmax(0,1fr))]">
 {leader&&<div className="col-span-2 min-w-0 md:col-span-1"><dt className="text-xs font-medium text-slate-500">{term('rank')}</dt><dd className="mt-1 flex flex-wrap items-baseline gap-x-2 gap-y-1"><span className="text-lg font-bold tabular-nums text-slate-900">#{val(leader.rank)}</span><span className="text-sm font-semibold text-slate-900">{leader.rider_name_snapshot}</span>{renderRiderCountry?.(leader.rider_id)}</dd></div>}
 {metric('finishers',finished+' / '+results.length)}
 {['finish_points','sprint_points','mountain_points'].map(k=>points(k)!=null?<React.Fragment key={k}>{metric(k,points(k))}</React.Fragment>:null)}
 {report.incidentEvidenceAvailable===true&&metric('incidents',incidents.length)}
 </dl>)}
 {section('riderResults',<div className="divide-y divide-slate-200">
 {results.map(r=>{
 const id=r.rider_id;
 const phases=tactics.filter(p=>p.riderId===id).sort((a,b)=>a.phaseNumber-b.phaseNumber);
 const rec=recovery.find(p=>p.riderId===id);
 const cmd=commands.find(p=>p.riderId===id);
 const energy=list(report.energy).filter(p=>p.riderId===id);
 const objectives=list(report.objectives).filter(p=>p.riderId===id);
 const recs=recommendations.filter(p=>p.riderId===id);
 const riderIncidents=incidents.filter(p=>p.rider_id===id);
 return <details key={id} className="group py-2" open={r===leader?true:undefined}>
 <summary className="list-none cursor-pointer rounded-xl px-2 py-3 hover:bg-slate-50 focus-visible:outline focus-visible:outline-2 focus-visible:outline-yellow-500">
 <div className="flex flex-wrap items-center gap-3">
 <span className={'flex h-11 min-w-11 items-center justify-center rounded-xl px-2 text-lg font-bold tabular-nums '+(r.rank<=3?'bg-yellow-100 text-yellow-950':'bg-slate-100 text-slate-800')}>{r.rank!=null?'#'+val(r.rank):term(r.status)}</span>
 <div className="min-w-[150px] flex-1"><div className="flex flex-wrap items-center gap-x-2 gap-y-1"><span className="font-bold text-base">{r.rider_name_snapshot}</span>{renderRiderCountry?.(id)}</div><div className="text-xs text-slate-600">{[term(cmd?.stageRole),term(r.status)].filter(Boolean).join(' · ')}</div></div>
 <div className="grid grid-cols-3 gap-x-5 gap-y-2 sm:items-center">
 {r.gap_seconds!=null&&metric('gap_seconds',r.gap_seconds)}
 {r.finish_points!=null&&metric('finish_points',r.finish_points)}
 {rec?.finishEnergy!=null&&metric('finishEnergy',rec.finishEnergy)}
 </div>
 <span aria-hidden className="text-slate-500 transition-transform group-open:rotate-180">⌄</span>
 </div>
 </summary>
 <div className="space-y-4 rounded-xl bg-slate-50 p-3 sm:p-4">
 {rec&&<div><h4 className="font-semibold mb-2">{term('recovery')}</h4><dl className="grid grid-cols-2 gap-4 sm:grid-cols-3 xl:grid-cols-5">{['startEnergy','finishEnergy','fatigueBefore','fatigueAfterStage','estimatedDaysToFullRecovery'].filter(k=>rec[k]!=null).map(k=><React.Fragment key={k}>{metric(k,rec[k])}</React.Fragment>)}</dl></div>}
 {phases.length>0&&<div><h4 className="font-semibold mb-2">{term('tacticalAnalysis')}</h4><div className="grid gap-3 md:grid-cols-2">{phases.map(p=>{
 const e=observed(energy.filter(x=>x.phaseNumber===p.phaseNumber));
 const o=observed(objectives.filter(x=>x.phaseNumber===p.phaseNumber));
 return <div key={p.phaseNumber} className="rounded-xl border border-slate-200 bg-white p-3">
 <div className="flex flex-wrap justify-between items-center gap-2"><span className="font-semibold">{term('phaseNumber')} {val(p.phaseNumber)}</span><span className={'rounded-full border px-2 py-1 text-xs font-semibold '+(tone[p.status]??tone.not_assessable)}>{term(p.status)}</span></div>
 <dl className="mt-3 grid grid-cols-2 gap-3 text-sm"><div><dt className="text-xs text-slate-500">{term('savedCommand')}</dt><dd className="font-medium">{term(p.savedCommand)||'—'}</dd></div><div><dt className="text-xs text-slate-500">{term('resolvedCommand')}</dt><dd className="font-medium">{term(p.resolvedCommand)||'—'}</dd></div></dl>
 {p.reason&&<p className="mt-3 text-sm text-slate-600">{term(p.reason)}</p>}
 {e.length+o.length>0&&<dl className="mt-3 border-t border-slate-100 pt-2 grid grid-cols-[1fr_auto] gap-1 text-xs">{[...e,...o].map((x,i)=><React.Fragment key={i}><dt className="text-slate-600">{term(x.code)}</dt><dd className="font-semibold tabular-nums">{val(x.value)}</dd></React.Fragment>)}</dl>}
 </div>})}</div></div>}
 {riderIncidents.length>0&&<div><h4 className="font-semibold mb-1">{term('incidents')}</h4>{riderIncidents.map((x,i)=><p key={i} className="text-sm">{term(x.incident_type)} · {term(x.incident_severity)}{x.km_marker!=null?' · '+val(x.km_marker)+' km':''}{x.time_loss_seconds!=null?' · '+term('time_loss_seconds')+': '+val(x.time_loss_seconds):''}</p>)}</div>}
 {recs.length>0&&<div><h4 className="font-semibold mb-1">{term('recommendations')}</h4><ul className="list-disc ml-5 text-sm space-y-1">{recs.map((x,i)=><li key={i}>{term(x.code)}</li>)}</ul></div>}
 </div>
 </details>})}
 </div>)}
 {resources.length>0&&section('resources',<div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">{resources.flatMap((r,i)=>Object.entries(r).filter(([,v])=>v!=null).map(([k,v])=><dl key={i+':'+k} className="rounded-xl bg-slate-50 p-3">{metric(k,v)}</dl>))}</div>)}
 {list(report.commentary).length>0&&section('commentary',<div className="space-y-2">{list(report.commentary).slice().sort((a,b)=>Number(a.event_order)-Number(b.event_order)).map((event,i)=><div key={i} className="rounded-xl border-l-4 border-yellow-400 bg-slate-50 p-3"><div className="text-xs text-slate-500">{event.km_marker!=null?val(event.km_marker)+' km':''}</div>{event.title&&<p className="font-semibold">{event.title}</p>}{event.description&&<p className="text-sm">{event.description}</p>}</div>)}</div>)}
 {recommendations.some(r=>!r.riderId)&&section('recommendations',<ul className="list-disc ml-5 text-sm">{recommendations.filter(r=>!r.riderId).map((r,i)=><li key={i}>{term(r.code)}</li>)}</ul>)}
 </article>;
}
