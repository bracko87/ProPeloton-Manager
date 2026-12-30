import React, { useEffect, useState } from 'react'
import { useLocation, Link } from 'react-router'
import { useTranslation } from 'react-i18next'
import { supabase } from '../../lib/supabase'
import { getRiderImageUrl } from '../../features/squad/utils/rider-ui'

type Option = { rider_id: string; display_name: string; is_own: boolean; is_scouted: boolean; is_shortlisted: boolean }
type Metric = { exact?: number | null; label?: string }
type Profile = { profile: { id: string; displayName: string; firstName?: string; lastName?: string; countryCode?: string; ageYears?: number; role?: string; imageUrl?: string }; source: string; metrics: { overall?: Metric; potential?: Metric; attributes?: Record<string, Metric> } }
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
        const requested=[...new Set((embedded ? [initialRiderId,initialRightRiderId] : [params.get('left'),params.get('right'),...params.getAll('rider')]).filter((id): id is string=>!!id))].slice(0,2)
        setOptions(rows)
        setIds([...new Set([...requested.filter(id=>rows.some(r=>r.rider_id===id)),...rows.map(r=>r.rider_id)])].slice(0,2))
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
  const fullName=(p:Profile)=>[p.profile.firstName,p.profile.lastName].filter(Boolean).join(' ')||p.profile.displayName
  const country=(p:Profile)=>{const code=p.profile.countryCode; if(!code)return '—';try{return new Intl.DisplayNames([navigator.language],{type:'region'}).of(code.toUpperCase())||code}catch{return code}}
  const sourceLabel=(o:Option)=>o.is_own?t('compare.ownTeam',{defaultValue:'My team'}):o.is_scouted?t('compare.scouted',{defaultValue:'Scouted'}):t('compare.shortlisted',{defaultValue:'Shortlisted'})
  const metric=(p:Profile,key:string)=>key==='overall'||key==='potential'?p.metrics?.[key]:p.metrics?.attributes?.[key]
  return <section className="space-y-5 text-slate-900">
    {!embedded&&<header className="rounded-2xl bg-slate-900 p-6 text-white">
      <div className="text-xs font-semibold uppercase tracking-widest text-yellow-400">ProPeloton Manager</div>
      <h1 className="mt-2 text-2xl font-bold">{t('compare.title',{defaultValue:'Compare riders'})}</h1>
      <p className="mt-2 text-sm text-slate-300">{t('compare.selectTwo',{defaultValue:'Select two eligible riders.'})}</p>
    </header>}
    {error&&<div role="alert" className="rounded-lg bg-rose-50 p-3 text-rose-700">{error}</div>}
    <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
      <div className="mb-3 flex items-center justify-between"><h2 className="text-base font-bold">{t('compare.title')} <span className="ml-2 text-xs font-normal text-slate-500">{ids.length}/2</span></h2><button type="button" className="text-xs underline" onClick={()=>setIds(options.map(o=>o.rider_id).slice(0,2))}>{t('compare.reset',{defaultValue:'Reset'})}</button></div>
      <div className="grid gap-3 sm:grid-cols-2">
        {Array.from({length:2},(_,i)=><select key={i} aria-label={t('compare.selectRider')+' '+(i+1)} value={ids[i]??''} className="w-full rounded-lg border border-slate-300 bg-slate-50 px-3 py-3 text-sm font-semibold" onChange={e=>{const value=e.target.value;setIds(prev=>{const next=[...prev];if(value)next[i]=value;else next.splice(i,1);return next.filter(Boolean)})}}>
          <option value="" disabled>{t('compare.selectRider')}</option>
          {[['own',t('compare.ownTeam')],['scouted',t('compare.scouted')],['shortlist',t('compare.shortlisted')]].map(([key,label])=><optgroup key={key} label={label}>{options.filter(o=>(key==='own'?o.is_own:key==='scouted'?!o.is_own&&o.is_scouted:!o.is_own&&!o.is_scouted&&o.is_shortlisted)&&(!ids.includes(o.rider_id)||ids[i]===o.rider_id)).map(o=><option key={o.rider_id} value={o.rider_id}>{o.display_name}</option>)}</optgroup>)}
        </select>)}
      </div>
      {loading&&<p className="mt-2 text-xs">{t('compare.loadingOptions')}</p>}
    </div>
    {detailLoading&&<p role="status">{t('compare.loading')}</p>}
    {profiles.length===2&&<div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="min-w-[620px]">
        <div className="grid grid-cols-[1fr_1.2fr_1fr] items-center bg-slate-900 px-4 py-2 text-white">
          {profiles.map((p,i)=><React.Fragment key={p.profile.id}>{i===1&&<div className="text-center text-xs font-bold uppercase tracking-widest text-yellow-400">{t('compare.diff')}</div>}<div className="grid grid-cols-2 items-center gap-2 rounded-lg bg-white p-2 text-slate-900"><img src={getRiderImageUrl(p.profile.imageUrl)} alt="" className="mx-auto h-20 w-full max-w-[150px] rounded-lg bg-white object-contain"/><div><div className="flex items-center gap-2 text-sm font-bold text-slate-900">{/^[a-z]{2}$/i.test(p.profile.countryCode??'')&&<img src={'https://flagcdn.com/w40/'+p.profile.countryCode!.toLowerCase()+'.png'} alt={country(p)} className="h-4 w-6 rounded-sm object-cover"/>}<Link className="text-inherit no-underline" to={(p.source==='own'?'/dashboard/my-riders/':'/dashboard/external-riders/')+p.profile.id}>{fullName(p)}</Link></div><div className="text-xs font-medium text-slate-700">{country(p)} · {t('common.age')} {p.profile.ageYears??'—'} · {p.profile.role??'—'}</div><div className="text-xs font-semibold text-slate-800">{sourceLabel(options.find(o=>o.rider_id===p.profile.id)!)}{p.source==='shortlist'&&<> · <Link className="underline" to={'/dashboard/external-riders/'+p.profile.id}>{t('compare.scoutRider')}</Link></>}</div></div></div></React.Fragment>)}
        </div>
        {groups.map(([group,...keys])=><div key={group}><h3 className="border-y border-slate-200 bg-slate-100 px-4 py-2 text-xs font-bold uppercase tracking-wider">{t(group)}</h3>{keys.map(key=>{
          const a=metric(profiles[0],key),b=metric(profiles[1],key);const x=a?.exact,y=b?.exact;const d=typeof x==='number'&&typeof y==='number'?x-y:null;
          return <div key={key} className="grid grid-cols-[1fr_1.2fr_1fr] items-center border-b border-slate-100 px-4 py-2">
            <div className={'text-center text-lg font-bold tabular-nums '+(d!==null&&d>0?'text-emerald-700':d!==null&&d<0?'text-rose-600':'text-slate-700')}>{x??a?.label??'—'}</div>
            <div><div className="mb-1 text-center text-xs font-semibold text-slate-600">{t(labels[key]??'skills.'+key)}</div><div className="relative grid h-6 grid-cols-2 items-center rounded bg-slate-100"><div className="flex justify-end border-r border-slate-400">{d!==null&&d>0&&<div className="flex h-5 min-w-8 items-center justify-center rounded-l bg-emerald-600 px-1 text-xs font-bold text-white" style={{width:Math.min(100,Math.max(12,d*4))+'%'}}>+{d}</div>}</div><div>{d!==null&&d<0&&<div className="flex h-5 min-w-8 items-center justify-center rounded-r bg-emerald-600 px-1 text-xs font-bold text-white" style={{width:Math.min(100,Math.max(12,-d*4))+'%'}}>+{-d}</div>}</div>{d===0&&<span className="absolute inset-0 text-center text-xs leading-6">0</span>}{d===null&&<span className="absolute inset-0 text-center text-xs leading-6 text-slate-500">—</span>}</div></div>
            <div className={'text-center text-lg font-bold tabular-nums '+(d!==null&&d<0?'text-emerald-700':d!==null&&d>0?'text-rose-600':'text-slate-700')}>{y??b?.label??'—'}</div>
          </div>
        })}</div>)}
      </div>
    </div>}
    {profiles.length>0&&profiles.length!==2&&<div className="overflow-x-auto rounded-xl border bg-white">
      <table className="w-full min-w-[560px] table-fixed text-sm">
        <thead><tr><th className="w-36 p-4 text-left">{t('compare.attribute')}</th>{profiles.map(p=><th key={p.profile.id} className="border-l p-4 align-top">
          <img className="mx-auto h-20 w-20 rounded-xl object-cover" src={getRiderImageUrl(p.profile.imageUrl)} alt=""/>
          <div className="mt-2 font-bold">{fullName(p)}</div>
          <div className="text-xs font-normal text-slate-500">{country(p)} · {t('common.age')} {p.profile.ageYears??'—'} · {p.profile.role??'—'}</div>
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
