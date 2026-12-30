import React, { useEffect, useState } from 'react'
import { useLocation, Link } from 'react-router'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../lib/supabase'
import { getRiderImageUrl } from '../../features/squad/utils/rider-ui'

type Option = { rider_id: string; display_name: string; is_own: boolean; is_scouted: boolean; is_shortlisted: boolean }
type Metric = { exact?: number | null; label?: string }
type Profile = { profile: { id: string; displayName: string; countryCode?: string; ageYears?: number; role?: string; imageUrl?: string }; source: string; metrics: { overall?: Metric; potential?: Metric; attributes?: Record<string, Metric> } }
const groups = [
  ['common.overall','overall','potential'],
  ['compare.technical','sprint','climbing','time_trial','flat'],
  ['compare.physical','endurance','recovery','resistance'],
  ['compare.mental','race_iq','teamwork'],
]
const labels: Record<string,string> = {overall:'common.overall',potential:'common.potential',time_trial:'skills.timeTrial',race_iq:'skills.raceIq'}
export type ComparisonDataSource = {
  options: () => Promise<Option[]>
  profile: (id: string) => Promise<Profile>
}
const liveSource: ComparisonDataSource = {
  async options() {
    const {data,error}=await supabase.rpc('get_rider_comparison_options_v1')
    if(error) throw error
    return (data ?? []) as Option[]
  },
  async profile(id) {
    const {data,error}=await supabase.rpc('get_rider_comparison_profile_v1',{p_rider_id:id})
    if(error) throw error
    return data as Profile
  }
}
export default function CompareRidersPage({source=liveSource, embedded=false, initialRiderId, initialRightRiderId}: {source?: ComparisonDataSource; embedded?: boolean; initialRiderId?: string | null; initialRightRiderId?: string | null} = {}): JSX.Element {
  const { t } = useTranslation('riderProfile')
  const location = useLocation()
  const [options,setOptions] = useState<Option[]>([])
  const [ids,setIds] = useState<string[]>([])
  const [profiles,setProfiles] = useState<Profile[]>([])
  const [filter,setFilter] = useState('all')
  const [search,setSearch] = useState('')
  const [error,setError] = useState('')
  const [loading,setLoading] = useState(true)
  const [detailLoading,setDetailLoading] = useState(false)
  useEffect(() => {
    let active=true
    setLoading(true); setError(''); setIds([]); setProfiles([])
    void (async () => {
      try {
        const rows=await source.options()
        if(!active) return
        const params=new URLSearchParams(location.search)
        const requested=[...new Set((embedded ? [initialRiderId,initialRightRiderId] : [params.get('left'),params.get('right'),...params.getAll('rider')]).filter((id): id is string=>!!id))].slice(0,4)
        setOptions(rows)
        setIds(requested.filter(id=>rows.some(r=>r.rider_id===id)))
      } catch(e) { if(active) setError(t('compare.loadOptionsFailed')) }
      finally { if(active) setLoading(false) }
    })()
    return ()=>{active=false}
  },[location.search,t,source,embedded,initialRiderId,initialRightRiderId])
  useEffect(()=>{
    let active=true
    setProfiles([]); setDetailLoading(ids.length>0)
    void Promise.all(ids.map(id=>source.profile(id))).then(rows=>{if(active)setProfiles(rows)}).catch(()=>{if(active)setError(t('compare.loadRightFailed'))}).finally(()=>{if(active)setDetailLoading(false)})
    return ()=>{active=false}
  },[ids,t,source])
  const sourceLabel=(o:Option)=>o.is_own?t('compare.ownTeam',{defaultValue:'My team'}):o.is_scouted?t('compare.scouted',{defaultValue:'Scouted'}):t('compare.shortlisted',{defaultValue:'Shortlisted'})
  const visible=options.filter(o=>(filter==='all'||(filter==='own'&&o.is_own)||(filter==='scouted'&&o.is_scouted)||(filter==='shortlist'&&o.is_shortlisted))&&o.display_name.toLowerCase().includes(search.toLowerCase()))
  const metric=(p:Profile,key:string)=>key==='overall'||key==='potential'?p.metrics?.[key]:p.metrics?.attributes?.[key]
  return <section className="space-y-5 text-slate-900">
    {!embedded&&<header className="rounded-2xl bg-slate-900 p-6 text-white">
      <div className="text-xs font-semibold uppercase tracking-widest text-yellow-400">ProPeloton Manager</div>
      <h1 className="mt-2 text-2xl font-bold">{t('compare.title',{defaultValue:'Compare riders'})}</h1>
      <p className="mt-2 text-sm text-slate-300">{t('compare.selectUpToFour',{defaultValue:'Select up to four eligible riders.'})}</p>
    </header>}
    {error&&<div role="alert" className="rounded-lg bg-rose-50 p-3 text-rose-700">{error}</div>}
    <div className="rounded-xl border border-slate-200 bg-white p-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="font-semibold">{t('compare.selectRider')} · {ids.length}/4</h2>
        <button type="button" className="text-sm underline" onClick={()=>setIds([])}>{t('common.clear')}</button>
      </div>
      <div className="my-3 flex flex-wrap gap-2">{[['all','All'],['own','My team'],['scouted','Scouted'],['shortlist','Shortlist']].map(([key,label])=><button type="button" key={key} aria-pressed={filter===key} onClick={()=>setFilter(key)} className={'rounded-lg px-3 py-2 text-sm '+(filter===key?'bg-slate-900 text-white':'bg-slate-100')}>{t('compare.filter_'+key,{defaultValue:label})}</button>)}</div>
      <input aria-label={t('compare.selectRider')} value={search} onChange={e=>setSearch(e.target.value)} placeholder={t('compare.search',{defaultValue:'Search riders'})} className="w-full rounded-lg border p-2"/>
      <div className="mt-3 grid max-h-64 gap-2 overflow-auto sm:grid-cols-2 lg:grid-cols-3">
        {visible.map(o=><label key={o.rider_id} className="flex items-center gap-3 rounded-lg border p-3"><input type="checkbox" checked={ids.includes(o.rider_id)} disabled={!ids.includes(o.rider_id)&&ids.length>=4} onChange={e=>setIds(prev=>e.target.checked?[...prev,o.rider_id].slice(0,4):prev.filter(id=>id!==o.rider_id))}/><span><span className="block font-medium">{o.display_name}</span><span className="text-xs text-slate-500">{sourceLabel(o)}</span></span></label>)}
      </div>
      {loading&&<p>{t('compare.loadingOptions')}</p>}
    </div>
    {detailLoading&&<p role="status">{t('compare.loading')}</p>}
    {profiles.length>0&&<div className="overflow-x-auto rounded-xl border bg-white">
      <table className="w-full min-w-[560px] table-fixed text-sm">
        <thead><tr><th className="w-36 p-4 text-left">{t('compare.attribute')}</th>{profiles.map(p=><th key={p.profile.id} className="border-l p-4 align-top">
          <img className="mx-auto h-20 w-20 rounded-xl object-cover" src={getRiderImageUrl(p.profile.imageUrl)} alt=""/>
          <div className="mt-2 font-bold">{p.profile.displayName}</div>
          <div className="text-xs font-normal text-slate-500">{p.profile.countryCode} · {p.profile.ageYears} · {p.profile.role}</div>
          <div className="mt-2 text-xs">{sourceLabel(options.find(o=>o.rider_id===p.profile.id)!)}</div>
          {p.source==='shortlist'&&<Link className="mt-2 block text-blue-700 underline" to={'/dashboard/external-riders/'+p.profile.id}>{t('compare.scoutRider',{defaultValue:'Scout rider'})}</Link>}
          <button type="button" className="mt-2 text-xs underline" onClick={()=>setIds(prev=>prev.filter(id=>id!==p.profile.id))}>{t('compare.remove',{defaultValue:'Remove'})}</button>
        </th>)}</tr></thead>
        <tbody>{groups.map(([group,...keys])=><React.Fragment key={group}><tr><th colSpan={profiles.length+1} className="bg-slate-100 p-3 text-left uppercase tracking-wide">{t(group,{defaultValue:group.split('.').pop()})}</th></tr>{keys.map(key=>{
          const values=profiles.map(p=>metric(p,key)?.exact).filter((v):v is number=>typeof v==='number'&&Number.isFinite(v))
          const max=values.length>1?Math.max(...values):null
          return <tr key={key} className="border-t"><th className="p-3 text-left font-medium">{t(labels[key]??'skills.'+key)}</th>{profiles.map(p=>{
            const m=metric(p,key);const n=m?.exact;const exact=typeof n==='number'&&Number.isFinite(n)
            return <td key={p.profile.id} className="border-l p-3"><div className={'font-semibold '+(exact&&n===max?'text-emerald-700':'')}>{exact?n:m?.label??'—'}</div>{exact&&<div className="mt-1 h-1.5 rounded bg-slate-100"><div className="h-full rounded bg-slate-600" style={{width:Math.max(0,Math.min(100,n))+'%'}}/></div>}</td>
          })}</tr>
        })}</React.Fragment>)}</tbody>
      </table>
    </div>}
  </section>
}
