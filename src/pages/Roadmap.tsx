import React, { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAppAdmin } from '../hooks/useAppAdmin'
import { useAuth } from '../context/AuthProvider'

const stages = ['ideas','planned','development','testing','ready','deployment','completed','archived'] as const
const names = ['Ideas','Planned','In development','Testing','Ready','Deployment','Completed','Archived']
type Task = { id: string; title: string; description: string; stage: typeof stages[number]; position: number; priority: string; published: boolean; labels: string[]; due_at: string | null }
const blank = (stage: Task['stage'] = 'ideas'): Task => ({id:'',title:'',description:'',stage,position:0,priority:'normal',published:false,labels:[],due_at:null})
const control = 'rounded border border-slate-300 bg-white px-3 py-2 text-sm'
export default function RoadmapPage({preview = false}: {preview?: boolean}) {
 const {user} = useAuth()
 const {isAdmin,loading:adminLoading} = useAppAdmin()
 const admin = preview || (!adminLoading && isAdmin)
 const [tasks,setTasks] = useState<Task[]>(()=>preview?stages.map((stage,i)=>({...blank(stage),id:'preview-'+i,title:['New sponsor options','Season calendar improvements','Rider training improvements','Race balance validation','Notification interface','Release preparation','Previous game update','Historical task'][i],description:'Fictional example for local interface testing.',published:i%2===0,position:i})):[])
 const [draft,setDraft] = useState<Task|null>(null)
 const [notes,setNotes] = useState<Record<string,string>>({})
 const [noteStatus,setNoteStatus] = useState('')
 const [search,setSearch] = useState('')
 const [importOpen,setImportOpen] = useState(false)
 const [importText,setImportText] = useState('')
 const [error,setError] = useState('')
 const [loading,setLoading] = useState(!preview)
 const [busy,setBusy] = useState(false)
 const [revision,setRevision] = useState(0)
 useEffect(()=>{
   setDraft(null)
   if(preview) return
   let active=true
   setTasks([]);setLoading(true);setError('')
   async function load(){
     const rows: Task[]=[]
     for(let offset=0;;offset+=500){
       const {data,error}=await supabase.from('ppm_roadmap_tasks').select('*').order('position').order('id').range(offset,offset+499)
       if(!active)return
       if(error){setError(error.message);setLoading(false);return}
       rows.push(...(data as Task[]))
       if(data.length<500)break
     }
     setTasks(rows);setLoading(false)
   }
   void load().catch(()=>{if(active){setError('Unable to load roadmap');setLoading(false)}})
   return ()=>{active=false}
 },[user?.id,admin,preview,revision])
 async function save(){
   if(!admin||!draft||!draft.title.trim()||busy)return
   setBusy(true);setError('')
   const {id,...fields}=draft
   const values={...fields,title:fields.title.trim()}
   try{
     if(preview){setTasks(old=>id?old.map(t=>t.id===id?{id,...values}:t):[...old,{id:crypto.randomUUID(),...values}])}
     else {
       const result=id?await supabase.from('ppm_roadmap_tasks').update(values).eq('id',id).select('id').single():await supabase.from('ppm_roadmap_tasks').insert(values).select('id').single()
       if(result.error)throw result.error
       setRevision(n=>n+1)
     }
     setDraft(null)
   }catch(e){setError((e as Error).message||'Unable to save task')}finally{setBusy(false)}
 }
 useEffect(()=>{
   setNoteStatus('')
   if(!admin||!draft?.id||preview)return
   const id=draft.id
   let active=true
   setNotes(old=>({...old,[id]:''}))
   setNoteStatus('Loading private notes…')
   void (async()=>{
     try{
       const {data,error}=await supabase.from('ppm_roadmap_private').select('internal_notes').eq('task_id',id).maybeSingle()
       if(!active)return
       if(error)throw error
       setNotes(old=>({...old,[id]:data?.internal_notes??''}))
       setNoteStatus('')
     }catch{if(active)setNoteStatus('Unable to load private notes. Reopen task to retry.')}
   })()
   return ()=>{active=false}
 },[admin,draft?.id,preview])
 async function saveNotes(){
   if(!admin||!draft?.id||busy||noteStatus.startsWith('Loading')||noteStatus.startsWith('Unable to load'))return
   if(preview){setNoteStatus('Preview notes saved');return}
   setBusy(true)
   try{
     const {error}=await supabase.from('ppm_roadmap_private').upsert({task_id:draft.id,internal_notes:notes[draft.id]??''},{onConflict:'task_id'})
     if(error)throw error
     setNoteStatus('Private notes saved')
   }catch{setNoteStatus('Unable to save private notes. Retry.')}finally{setBusy(false)}
 }
 async function copyTask(t:Task){
   try{
     await navigator.clipboard.writeText(['ProPeloton Manager development task','Roadmap task ID: '+t.id,'Title: '+t.title,'Stage: '+t.stage,'Priority: '+t.priority,'Description: '+t.description,'Please help implement this task. Do not deploy without approval.'].join('\n'))
     window.alert('Task copied. Paste it into a new ChatGPT conversation.')
   }catch{setError('Clipboard unavailable. Please copy the task description manually.')}
 }
 function importTask(){
   if(!admin)return
   try{
     const v=JSON.parse(importText)
     if(!v||typeof v.title!=='string'||!v.title.trim()||v.title.length>300)throw new Error('A title of 1–300 characters is required.')
     if(v.description!==undefined&&typeof v.description!=='string')throw new Error('Description must be text.')
     if(v.stage!==undefined&&!stages.includes(v.stage))throw new Error('Invalid stage.')
     if(v.priority!==undefined&&!['low','normal','high','urgent'].includes(v.priority))throw new Error('Invalid priority.')
     if(v.labels!==undefined&&(!Array.isArray(v.labels)||!v.labels.every((x:unknown)=>typeof x==='string')))throw new Error('Labels must be an array of strings.')
     setDraft({...blank(v.stage),title:v.title.trim(),description:v.description??'',priority:v.priority??'normal',labels:v.labels??[],published:false})
     setImportOpen(false);setImportText('');setError('')
   }catch(e){setError((e as Error).message||'Invalid task JSON')}
 }
 const visible=tasks.filter(t=>(admin||t.published)&& (t.title+' '+t.description).toLowerCase().includes(search.toLowerCase()))
 return <section className="space-y-4 text-slate-900">
 <header className="flex flex-wrap items-center justify-between gap-3"><h1 className="text-xl font-semibold">Development Roadmap</h1>{admin&&<div className="flex gap-2"><button className={control} onClick={()=>setImportOpen(v=>!v)}>Import from ChatGPT</button><button className="rounded bg-slate-800 px-4 py-2 text-sm text-white" onClick={()=>setDraft(blank())}>+ New task</button></div>}</header>
 {admin&&importOpen&&<section className="rounded-lg border bg-white p-4 space-y-3"><h2 className="font-semibold">Import from ChatGPT</h2><p className="text-sm">Ask ChatGPT for a JSON object with title, description, stage, priority and labels. Paste it below to review before saving.</p><textarea className={control+' block w-full'} rows={6} value={importText} onChange={e=>setImportText(e.target.value)} placeholder={'{"title":"New task","description":"Details","stage":"ideas","priority":"normal","labels":[]}'}/><button className={control} onClick={importTask}>Review task</button></section>}
 {preview&&<p className="text-sm text-amber-700">Local preview — changes are not saved to the database.</p>}
 <input className={control} placeholder="Search tasks" aria-label="Search tasks" value={search} onChange={e=>setSearch(e.target.value)}/>
 {error&&<p role="alert" className="text-sm text-red-700">{error} <button onClick={()=>setRevision(n=>n+1)}>Retry</button></p>}
 {loading?<p>Loading roadmap…</p>:<div className="flex gap-3 overflow-x-auto pb-4 snap-x">
 {stages.map((stage,i)=><section key={stage} className="snap-start shrink-0 rounded-lg bg-slate-100 p-3 space-y-3" style={{width:'calc((100% - 48px) / 5)',minWidth:190}}>
 <h2 className="text-sm font-semibold">{names[i]} <span className="text-slate-500">{visible.filter(t=>t.stage===stage).length}</span></h2>
 {visible.filter(t=>t.stage===stage).sort((a,b)=>a.position-b.position).map(t=><article key={t.id} className="rounded-lg border border-slate-200 bg-white p-3 space-y-2"><h3 className="text-sm font-semibold">{t.title}</h3><p className="text-xs text-slate-500">{t.priority}{admin&&!t.published?' · Private':''}</p><details className="text-sm"><summary>Details</summary><p className="whitespace-pre-wrap break-words">{t.description}</p>{t.labels.join(', ')}{t.due_at&&<p>{new Date(t.due_at).toLocaleDateString()}</p>}</details>{admin&&<div className="flex flex-wrap gap-2"><button className={control} onClick={()=>setDraft({...t})}>Edit / move</button><button className={control} onClick={()=>void copyTask(t)}>Copy for ChatGPT</button></div>}</article>)}
 {admin&&<button className="text-sm text-slate-600" onClick={()=>setDraft(blank(stage))}>+ Add task</button>}
 </section>)}</div>}
 {draft&&admin&&<form className="rounded-lg border bg-white p-4 space-y-3" onSubmit={e=>{e.preventDefault();void save()}}>
 <h2 className="font-semibold">{draft.id?'Edit task':'New task'}</h2>
 <label className="block text-sm">Title<input required maxLength={300} className={control+' block w-full'} value={draft.title} onChange={e=>setDraft({...draft,title:e.target.value})}/></label>
 <label className="block text-sm">Public description<textarea className={control+' block w-full'} value={draft.description} onChange={e=>setDraft({...draft,description:e.target.value})}/></label>
 <label className="block text-sm">Stage <select className={control} value={draft.stage} onChange={e=>setDraft({...draft,stage:e.target.value as Task['stage']})}>{stages.map((s,i)=><option key={s} value={s}>{names[i]}</option>)}</select></label>
 <label className="block text-sm">Priority <select className={control} value={draft.priority} onChange={e=>setDraft({...draft,priority:e.target.value})}>{['low','normal','high','urgent'].map(p=><option key={p}>{p}</option>)}</select></label>
 <label className="block text-sm">Labels (comma separated)<input key={draft.id} className={control+' block w-full'} defaultValue={draft.labels.join(', ')} onChange={e=>setDraft({...draft,labels:e.target.value.split(',').map(x=>x.trim()).filter(Boolean)})}/></label>
 <label className="block text-sm">Due date <input type="date" className={control} value={draft.due_at?.slice(0,10)??''} onChange={e=>setDraft({...draft,due_at:e.target.value?e.target.value+'T00:00:00Z':null})}/></label>
 <label className="block text-sm">Order <input type="number" className={control} value={draft.position} onChange={e=>setDraft({...draft,position:Number(e.target.value)})}/></label>
 <label className="block text-sm"><input type="checkbox" checked={draft.published} onChange={e=>setDraft({...draft,published:e.target.checked})}/> Publish to players</label>
 {draft.id&&<section className="rounded border border-slate-300 p-3 space-y-2"><h3 className="font-semibold text-sm">Private administrator notes</h3><p className="text-xs text-slate-500">Never visible to players. Save separately from public task details.</p><textarea aria-label="Private administrator notes" className={control+' block w-full'} disabled={busy||noteStatus.startsWith('Loading')||noteStatus.startsWith('Unable to load')} value={notes[draft.id]??''} onChange={e=>setNotes(old=>({...old,[draft.id]:e.target.value}))}/><button type="button" className={control} disabled={busy||noteStatus.startsWith('Loading')||noteStatus.startsWith('Unable to load')} onClick={()=>void saveNotes()}>Save private notes</button><p role="status" className="text-xs">{noteStatus}</p></section>}
 <div className="flex gap-2"><button disabled={busy} className="rounded bg-slate-800 px-4 py-2 text-white">Save</button><button type="button" disabled={busy} className={control} onClick={()=>setDraft(null)}>Cancel</button>{draft.id&&draft.stage!=='archived'&&<button type="button" className={control} onClick={()=>setDraft({...draft,stage:'archived',published:false})}>Archive task</button>}</div>
 </form>}
 </section>
}
