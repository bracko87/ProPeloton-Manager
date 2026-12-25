import React, { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../../lib/supabase'

type Report = { week_start: string; week_end: string; regular_training_days: number; camp_days: number; skills: {skill:string; change:number}[] }
export default function WeeklyTrainingReport({clubId,riderId,gameDate}: {clubId:string; riderId:string; gameDate?:unknown}) {
  const {t}=useTranslation('riderProfile')
  const [state,setState]=useState<{key:string; report:Report|null; error:boolean}|null>(null)
  const key=clubId+':'+riderId+':'+String(gameDate)
  useEffect(()=>{
    let active=true
    void (async()=>{
      try {
        const {data,error}=await supabase.rpc('get_rider_weekly_training_report_v1',{p_club_id:clubId,p_rider_id:riderId})
        if(active) setState({key,report:error?null:data as Report|null,error:!!error})
      } catch { if(active) setState({key,report:null,error:true}) }
    })()
    return ()=>{active=false}
  },[clubId,riderId,key])
  const report=state?.key===key?state.report:null
  const skills=Array.isArray(report?.skills)?report.skills.filter(s=>typeof s?.skill==='string'&&typeof s.change==='number'&&Number.isFinite(s.change)&&Math.round(Math.abs(s.change)*1000)>0):[]
  const label=(k:string)=>t('weeklyTrainingReport.skill.'+k,{defaultValue:k.replace(/_/g,' ').replace(/^./,c=>c.toUpperCase())})
  return <section className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
    <div className="flex flex-wrap items-start justify-between gap-3">
      <div>
    <h3 className="font-semibold text-slate-900">{t('weeklyTrainingReport.title',{defaultValue:'Weekly Training Report'})}</h3>
        {report&&<p className="text-xs text-slate-500">{report.week_start} – {report.week_end}</p>}
      </div>
      {report&&<div className="ml-auto flex flex-wrap gap-2 text-sm">
        <div className="rounded-md border border-blue-200 bg-blue-50 px-3 py-2 text-blue-800">{t('weeklyTrainingReport.regular',{defaultValue:'Regular training days'})}: <strong>{report.regular_training_days}</strong></div>
        <div className="rounded-md border border-emerald-200 bg-emerald-50 px-3 py-2 text-emerald-800">{t('weeklyTrainingReport.camp',{defaultValue:'Training camp days'})}: <strong>{report.camp_days}</strong></div>
      </div>}
    </div>
    {state?.key!==key?<p className="mt-2 text-sm text-slate-500">{t('weeklyTrainingReport.loading',{defaultValue:'Loading report…'})}</p>:state.error?<p className="mt-2 text-sm text-slate-500">{t('weeklyTrainingReport.error',{defaultValue:'Report temporarily unavailable.'})}</p>:!report?<p className="mt-2 text-sm text-slate-500">{t('weeklyTrainingReport.empty',{defaultValue:'No completed weekly report yet.'})}</p>:<>
      <h4 className="mt-3 text-sm font-semibold">{t('weeklyTrainingReport.areas',{defaultValue:'Weekly skill changes'})}</h4>
      {skills.length?<div className="relative grid grid-cols-1 md:grid-cols-2 gap-x-8"><div aria-hidden="true" className="hidden md:block absolute inset-y-0 left-1/2 w-px bg-slate-300 pointer-events-none" />{skills.map(s=><div key={s.skill} className="flex justify-between border-b border-slate-100 py-1 text-sm"><span>{label(s.skill)}</span><span className={s.change>0?'font-semibold tabular-nums text-emerald-700':'font-semibold tabular-nums text-red-600'}>{s.change>0?'+':''}{s.change.toFixed(3)}</span></div>)}</div>:<p className="text-sm text-slate-500">{t('weeklyTrainingReport.noProgress',{defaultValue:'No credited training progress this week.'})}</p>}
    </>}
    <p className="mt-3 text-xs text-slate-500">{t('weeklyTrainingReport.note',{defaultValue:'Training contributions only. Updated after weekly processing each in-game Monday.'})}</p>
  </section>
}
