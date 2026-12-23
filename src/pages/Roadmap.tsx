import React, { useEffect, useState, useRef } from 'react'
import { useTranslation } from 'react-i18next'
import { supabase } from '../lib/supabase'
import { useAuth } from '../context/AuthProvider'

const stages = ['ideas','planned','development','testing','ready','deployment','completed','archived'] as const
const names = ['Ideas','Planned','In development','Testing','Ready','Deployment','Completed','Archived']
type Task = { id: string; title: string; description: string; stage: typeof stages[number]; position: number; priority: string; published: boolean; labels: string[]; due_at: string | null }
const blank = (stage: Task['stage'] = 'ideas'): Task => ({id:'',title:'',description:'',stage,position:0,priority:'normal',published:false,labels:[],due_at:null})
const roadmapLabels: Record<string,string[]> = {"de":["Entwicklungsroadmap","Ideen","Geplant","In Entwicklung","Tests","Bereit","Veröffentlichung","Abgeschlossen","Archiviert","Aufgaben suchen","Neue Aufgabe","Aufgabe bearbeiten","Bearbeiten / verschieben","Speichern","Abbrechen","Titel","Öffentliche Beschreibung","Phase","Priorität","Reihenfolge","Für Spieler veröffentlichen","Details","Privat","Aufgabe hinzufügen","Aus ChatGPT importieren","Für ChatGPT kopieren","Aufgabe prüfen","Aufgabe archivieren","Private Administratornotizen","Private Notizen speichern","Fälligkeitsdatum","Labels (kommagetrennt)","Roadmap wird geladen…","Erneut versuchen"],"fr":["Feuille de route","Idées","Planifié","En développement","Tests","Prêt","Déploiement","Terminé","Archivé","Rechercher des tâches","Nouvelle tâche","Modifier la tâche","Modifier / déplacer","Enregistrer","Annuler","Titre","Description publique","Étape","Priorité","Ordre","Publier pour les joueurs","Détails","Privé","Ajouter une tâche","Importer depuis ChatGPT","Copier pour ChatGPT","Vérifier la tâche","Archiver la tâche","Notes privées administrateur","Enregistrer les notes privées","Échéance","Étiquettes (séparées par des virgules)","Chargement…","Réessayer"],"es":["Hoja de ruta","Ideas","Planificado","En desarrollo","Pruebas","Listo","Despliegue","Completado","Archivado","Buscar tareas","Nueva tarea","Editar tarea","Editar / mover","Guardar","Cancelar","Título","Descripción pública","Etapa","Prioridad","Orden","Publicar para jugadores","Detalles","Privado","Añadir tarea","Importar desde ChatGPT","Copiar para ChatGPT","Revisar tarea","Archivar tarea","Notas privadas del administrador","Guardar notas privadas","Fecha límite","Etiquetas (separadas por comas)","Cargando…","Reintentar"],"it":["Roadmap di sviluppo","Idee","Pianificato","In sviluppo","Test","Pronto","Distribuzione","Completato","Archiviato","Cerca attività","Nuova attività","Modifica attività","Modifica / sposta","Salva","Annulla","Titolo","Descrizione pubblica","Fase","Priorità","Ordine","Pubblica per i giocatori","Dettagli","Privato","Aggiungi attività","Importa da ChatGPT","Copia per ChatGPT","Rivedi attività","Archivia attività","Note private amministratore","Salva note private","Scadenza","Etichette (separate da virgole)","Caricamento…","Riprova"],"ru":["План разработки","Идеи","Запланировано","В разработке","Тестирование","Готово","Развёртывание","Завершено","Архив","Поиск задач","Новая задача","Редактировать задачу","Изменить / переместить","Сохранить","Отмена","Название","Публичное описание","Этап","Приоритет","Порядок","Опубликовать для игроков","Подробнее","Личное","Добавить задачу","Импорт из ChatGPT","Копировать для ChatGPT","Проверить задачу","Архивировать задачу","Личные заметки администратора","Сохранить личные заметки","Срок","Метки (через запятую)","Загрузка…","Повторить"],"hr":["Plan razvoja","Ideje","Planirano","U razvoju","Testiranje","Spremno","Objava","Završeno","Arhivirano","Pretraži zadatke","Novi zadatak","Uredi zadatak","Uredi / premjesti","Spremi","Odustani","Naslov","Javni opis","Faza","Prioritet","Redoslijed","Objavi igračima","Detalji","Privatno","Dodaj zadatak","Uvezi iz ChatGPT-a","Kopiraj za ChatGPT","Pregledaj zadatak","Arhiviraj zadatak","Privatne bilješke administratora","Spremi privatne bilješke","Rok","Oznake (odvojene zarezima)","Učitavanje…","Pokušaj ponovno"],"sr":["Plan razvoja","Ideje","Planirano","U razvoju","Testiranje","Spremno","Objava","Završeno","Arhivirano","Pretraži zadatke","Novi zadatak","Uredi zadatak","Uredi / premesti","Sačuvaj","Otkaži","Naslov","Javni opis","Faza","Prioritet","Redosled","Objavi igračima","Detalji","Privatno","Dodaj zadatak","Uvezi iz ChatGPT-a","Kopiraj za ChatGPT","Pregledaj zadatak","Arhiviraj zadatak","Privatne beleške administratora","Sačuvaj privatne beleške","Rok","Oznake (odvojene zarezima)","Učitavanje…","Pokušaj ponovo"]}
const roadmapKeys = ["Development Roadmap","Ideas","Planned","In development","Testing","Ready","Deployment","Completed","Archived","Search tasks","New task","Edit task","Edit / move","Save","Cancel","Title","Public description","Stage","Priority","Order","Publish to players","Details","Private","Add task","Import from ChatGPT","Copy for ChatGPT","Review task","Archive task","Private administrator notes","Save private notes","Due date","Labels (comma separated)","Loading roadmap…","Retry"]
const categories = [["Security","#991b1b","security|captcha|permission|auth|rls"],["Race engine","#dc2626","race engine|simulation|watchdog|recovery"],["Race tactics","#ea580c","tactic|race plan|strategy"],["Training","#ca8a04","training|attribute|coach"],["Fatigue & travel","#a16207","fatigue|travel|recovery camp"],["Equipment","#65a30d","equipment|bike|wheel|supplies"],["Transfers","#15803d","transfer|market|contract"],["Scouting","#059669","scout|talent"],["Youth development","#0d9488","u23|youth|junior"],["National teams","#0891b2","national|association"],["Calendar & registration","#0284c7","calendar|registration|application|schedule"],["Rankings & results","#2563eb","ranking|standings|result|points"],["Finance","#4338ca","finance|budget|salary|tax|prize"],["Sponsors","#7c3aed","sponsor|naming rights"],["Infrastructure","#a21caf","infrastructure|facility|building"],["UI & accessibility","#db2777","interface|layout|design|menu|accessibility|ui"],["Notifications","#be123c","notification|inbox|message"],["Premium & payments","#475569","premium|payment|stripe|coin"],["Localization","#78716c","translation|language|localization"],["General development","#94a3b8",""]]
function categoriesFor(t: Pick<Task,'title'|'description'|'labels'>){
 const explicit=categories.filter(c=>t.labels.includes('roadmap-category:'+c[0])).slice(0,3)
 if(explicit.length)return explicit
 const matches=categories.filter(c=>c[2]&&[t.title,t.description].some(value=>new RegExp('\\b(?:'+c[2]+')\\b','i').test(value)))
 return matches.length?matches.slice(0,3):[categories[categories.length-1]]
}
function RoadmapDescription({value}:{value:string}){
 const inline=(s:string)=>s.split(/(\*\*[^*]+\*\*)/g).map((part,i)=>part.startsWith('**')&&part.endsWith('**')?<strong key={i}>{part.slice(2,-2)}</strong>:part)
 return <div className="space-y-2 break-words text-sm leading-relaxed">{value.split(/\r?\n/).map((line,i)=>{
   const heading=line.match(/^\s*(#{1,6})\s+(.*)$/)
   if(heading)return <h3 key={i} className={heading[1].length<=2?'pt-3 text-lg font-bold':'pt-2 text-base font-semibold'}>{inline(heading[2])}</h3>
   if(/^\s*#+\s*$/.test(line))return null
   const bullet=line.match(/^\s*[-*]\s+(.*)$/)
   if(bullet)return <div key={i} className="flex gap-2 pl-3"><span>•</span><span>{inline(bullet[1])}</span></div>
   return line.trim()?<p key={i} className="whitespace-pre-wrap">{inline(line)}</p>:<div key={i} className="h-1"/>
 })}</div>
}
const control = 'rounded border border-slate-300 bg-white px-3 py-2 text-sm'
export default function RoadmapPage({preview = false}: {preview?: boolean}) {
 const {i18n} = useTranslation()
 const tr = (key:string) => roadmapLabels[i18n.language.split('-')[0]]?.[roadmapKeys.indexOf(key)] ?? key
 const {user} = useAuth()
 const [authorizedUser,setAuthorizedUser]=useState<string|null>(null)
 const admin = !!user?.id && authorizedUser===user.id
 useEffect(()=>{
   let active=true
   setAuthorizedUser(null)
   if(user?.id){const id=user.id;void Promise.resolve(supabase.rpc('can_manage_ppm_roadmap_v1')).then(({data,error})=>{if(active&&!error&&data===true)setAuthorizedUser(id)}).catch(()=>{})}
   return ()=>{active=false}
 },[user?.id])
 const [tasks,setTasks] = useState<Task[]>(()=>preview?stages.map((stage,i)=>({...blank(stage),id:'preview-'+i,title:['New sponsor options','Season calendar improvements','Rider training improvements','Race balance validation','Notification interface','Release preparation','Previous game update','Historical task'][i],description:'Fictional example for local interface testing.',published:i%2===0,position:i})):[])
 const boardRef=useRef<HTMLDivElement>(null)
 const [detailId,setDetailId]=useState<string|null>(null)
 const detail=tasks.find(t=>t.id===detailId&&(admin||t.published))
 const [draft,setDraft] = useState<Task|null>(null)
 const [notes,setNotes] = useState<Record<string,string>>({})
 const [noteStatus,setNoteStatus] = useState('')
 const [search,setSearch] = useState('')
 const [categoryFilter,setCategoryFilter]=useState('')
 const [priorityFilter,setPriorityFilter]=useState('')
 const [stageFilter,setStageFilter]=useState('')
 const [importOpen,setImportOpen] = useState(false)
 const [importText,setImportText] = useState('')
 const [error,setError] = useState('')
 const [loading,setLoading] = useState(!preview)
 const [busy,setBusy] = useState(false)
 const [dragId,setDragId] = useState<string|null>(null)
 const [dropStage,setDropStage] = useState<Task['stage']|null>(null)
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
   const values={...fields,title:fields.title.trim(),labels:[...fields.labels.filter(x=>!x.startsWith('roadmap-category:')),...categoriesFor(fields).map(c=>'roadmap-category:'+c[0])]}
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
 async function moveCard(id:string,stage:Task['stage']){
   setDragId(null);setDropStage(null)
   if(!admin||busy)return
   const task=tasks.find(t=>t.id===id)
   if(!task||task.stage===stage)return
   const position=Math.max(0,...tasks.filter(t=>t.stage===stage).map(t=>t.position))+1
   const patch={stage,position,...(stage==='archived'?{published:false}:{})}
   setBusy(true);setError('')
   try{
     if(!preview){
       const {error}=await supabase.from('ppm_roadmap_tasks').update(patch).eq('id',id).select('id').single()
       if(error)throw error
     }
     setTasks(old=>old.map(t=>t.id===id?{...t,...patch}:t))
     setDraft(old=>old?.id===id?{...old,...patch}:old)
   }catch(e){setError((e as Error).message||'Unable to move task')}finally{setBusy(false)}
 }
 async function copyTask(t:Task){
   try{
     await navigator.clipboard.writeText(['ProPeloton Manager development task','Roadmap task ID: '+t.id,'Title: '+t.title,'Stage: '+t.stage,'Priority: '+t.priority,'Categories: '+categoriesFor(t).map(c=>c[0]).join(', '),'Description: '+t.description,'Please help implement this task. Do not deploy without approval.'].join('\n'))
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
 async function loadPreview(file:File){
   if(!preview||!admin)return
   try{
     const rows=JSON.parse(await file.text())
     if(!Array.isArray(rows)||rows.length>10000)throw new Error('Expected a local task array.')
     const ids=new Set<string>()
     const validated:Task[]=rows.map(v=>{
       if(!v||typeof v.id!=='string'||!v.id||ids.has(v.id)||typeof v.title!=='string'||!v.title.trim()||v.title.length>300||typeof v.description!=='string'||!stages.includes(v.stage)||!Number.isFinite(v.position)||!['low','normal','high','urgent'].includes(v.priority)||!Array.isArray(v.labels)||!v.labels.every((x:unknown)=>typeof x==='string'))throw new Error('Invalid or duplicate preview task.')
       ids.add(v.id)
       return {id:v.id,title:v.title,description:v.description,stage:v.stage,position:v.position,priority:v.priority,labels:v.labels,published:false,due_at:null}
     })
     setTasks(validated);setDraft(null);setNotes({});setSearch('');setError('')
   }catch(e){setError((e as Error).message||'Unable to load preview')}
 }
 const visible=tasks.filter(t=>(admin||t.published)&& (t.title+' '+t.description).toLowerCase().includes(search.toLowerCase())&&(!categoryFilter||categoriesFor(t).some(c=>c[0]===categoryFilter))&&(!priorityFilter||t.priority===priorityFilter)&&(!stageFilter||t.stage===stageFilter))
 return <section className="space-y-4 text-slate-900">
 <header className="flex flex-wrap items-center justify-between gap-3"><h1 className="text-xl font-semibold">{tr("Development Roadmap")}</h1>{admin&&<div className="flex gap-2"><button className={control} onClick={()=>setImportOpen(v=>!v)}>{tr("Import from ChatGPT")}</button><button className="rounded bg-slate-800 px-4 py-2 text-sm text-white" onClick={()=>setDraft(blank())}>+ {tr('New task')}</button></div>}</header>
 {admin&&importOpen&&<section className="rounded-lg border bg-white p-4 space-y-3"><h2 className="font-semibold">{tr("Import from ChatGPT")}</h2><p className="text-sm">Ask ChatGPT for a JSON object with title, description, stage and priority. Paste it below to review before saving.</p><textarea className={control+' block w-full'} rows={6} value={importText} onChange={e=>setImportText(e.target.value)} placeholder={'{"title":"New task","description":"Details","stage":"ideas","priority":"normal"}'}/><button className={control} onClick={importTask}>{tr("Review task")}</button></section>}
 {preview&&<div className="space-y-2"><p className="text-sm text-amber-700">Local preview — changes are not saved to the database.</p>{admin&&<label className="text-xs text-slate-600">Load local roadmap JSON <input type="file" accept=".json,application/json" onChange={e=>{const file=e.target.files?.[0];if(file)void loadPreview(file);e.target.value=''}} /></label>}</div>}
 <div className="flex flex-wrap items-center gap-2 rounded-lg border bg-white p-3"><input className={control} placeholder={tr("Search tasks")} aria-label={tr("Search tasks")} value={search} onChange={e=>setSearch(e.target.value)}/><select aria-label="Category" className={control} value={categoryFilter} onChange={e=>setCategoryFilter(e.target.value)}><option value="">All categories</option>{categories.map(c=><option key={c[0]}>{c[0]}</option>)}</select><select aria-label="Priority" className={control} value={priorityFilter} onChange={e=>setPriorityFilter(e.target.value)}><option value="">All priorities</option>{["low","normal","high","urgent"].map(p=><option key={p}>{p}</option>)}</select><select aria-label="Stage" className={control} value={stageFilter} onChange={e=>setStageFilter(e.target.value)}><option value="">All stages</option>{stages.map((s,i)=><option key={s} value={s}>{tr(names[i])}</option>)}</select><button className="text-xs font-medium text-slate-600 hover:underline" onClick={()=>{setSearch("");setCategoryFilter("");setPriorityFilter("");setStageFilter("")}}>Clear filters</button></div>
 {error&&<p role="alert" className="text-sm text-red-700">{error} <button onClick={()=>setRevision(n=>n+1)}>{tr("Retry")}</button></p>}
 <div className="flex flex-wrap items-center gap-2 rounded-lg border bg-slate-800 p-2 text-xs text-white"><strong className="px-2">{visible.length} tickets</strong><button className="rounded-md bg-slate-700 px-3 py-2 text-lg font-bold text-white hover:bg-slate-600" aria-label="Previous columns" onClick={()=>boardRef.current?.scrollBy({left:-Math.max(190,boardRef.current.clientWidth/5),behavior:'smooth'})}>←</button>{stages.map((s,i)=><button key={s} className="rounded-md bg-slate-700 px-3 py-2 font-semibold text-white hover:bg-slate-600" onClick={()=>{const el=boardRef.current?.children[i] as HTMLElement|undefined;if(el&&boardRef.current)boardRef.current.scrollTo({left:el.offsetLeft-boardRef.current.offsetLeft,behavior:'smooth'})}}>{tr(names[i])} {visible.filter(t=>t.stage===s).length}</button>)}<button className="rounded-md bg-slate-700 px-3 py-2 text-lg font-bold text-white hover:bg-slate-600" aria-label="Next columns" onClick={()=>boardRef.current?.scrollBy({left:Math.max(190,boardRef.current.clientWidth/5),behavior:'smooth'})}>→</button></div>
 {loading?<p>{tr("Loading roadmap…")}</p>:<div ref={boardRef} className="relative flex gap-3 overflow-x-auto pb-4 snap-x" style={{height:'max(300px, calc(100dvh - 300px))'}}> 
 {stages.map((stage,i)=><section key={stage} className={"snap-start shrink-0 rounded-lg p-3 space-y-3 min-h-[220px] overflow-y-auto "+(dropStage===stage?"bg-yellow-100 ring-2 ring-yellow-500":"bg-slate-100")} onDragOver={e=>{if(admin&&dragId&&!busy){e.preventDefault();e.dataTransfer.dropEffect="move";setDropStage(stage)}}} onDragLeave={e=>{if(!e.currentTarget.contains(e.relatedTarget as Node))setDropStage(null)}} onDrop={e=>{if(admin&&dragId){e.preventDefault();void moveCard(dragId,stage)}}} style={{width:'calc((100% - 48px) / 5)',minWidth:190}}>
 <h2 className="text-sm font-semibold">{tr(names[i])} <span className="text-slate-500">{visible.filter(t=>t.stage===stage).length}</span></h2>
 {visible.filter(t=>t.stage===stage).sort((a,b)=>a.position-b.position).map(t=><article key={t.id} onClick={()=>setDetailId(t.id)} draggable={admin&&!busy} onDragStart={e=>{if(!admin||busy){e.preventDefault();return}e.dataTransfer.setData("text/plain",t.id);e.dataTransfer.effectAllowed="move";setDragId(t.id)}} onDragEnd={()=>{setDragId(null);setDropStage(null)}} className={"rounded-lg border bg-white p-3 space-y-2 "+(t.stage==='completed'?"border-green-400 ":"border-slate-200 ")+(admin?"cursor-grab active:cursor-grabbing ":"")+(dragId===t.id?"opacity-50":"")}><div className="flex items-start justify-between gap-2"><h3 className="text-sm font-semibold break-words min-w-0">{t.title}</h3><div className="flex shrink-0 gap-1">{categoriesFor(t).map(c=><span key={c[0]} role="img" aria-label={c[0]} title={c[0]} className="mt-1 h-3 w-3 rounded-full" style={{backgroundColor:c[1]}} />)}</div></div>{t.stage==='completed'&&<p className="text-xs font-medium text-green-700"><span aria-hidden="true">✓ </span>{tr("Completed")}</p>}<p className="text-xs text-slate-500">{t.priority}{admin&&!t.published?' · Private':''}</p><button className="text-sm text-slate-600 hover:underline" onClick={()=>setDetailId(t.id)}>{tr("Details")} →</button>{admin&&<div className="flex flex-wrap gap-2"><button className="text-xs text-slate-500 hover:underline" onClick={e=>{e.stopPropagation();setDraft({...t})}}>{tr("Edit / move")}</button><button className="text-xs text-slate-500 hover:underline" onClick={e=>{e.stopPropagation();void copyTask(t)}}>{tr("Copy for ChatGPT")}</button></div>}</article>)}
 {admin&&<button className="text-sm text-slate-600" onClick={()=>setDraft(blank(stage))}>+ {tr('Add task')}</button>}
 </section>)}</div>}
 {detail&&<div className="fixed inset-0 z-[100] flex items-center justify-center bg-black/50 p-4" onClick={()=>setDetailId(null)}><section role="dialog" aria-modal="true" aria-label={detail.title} className="w-full max-w-3xl max-h-[85vh] overflow-y-auto rounded-xl bg-white p-6 shadow-xl space-y-4" onClick={e=>e.stopPropagation()} onKeyDown={e=>{if(e.key==='Escape')setDetailId(null)}}><div className="flex items-start justify-between gap-4"><h2 className="text-xl font-semibold break-words">{detail.title}</h2><button autoFocus className={control} onClick={()=>setDetailId(null)} aria-label="Close details">×</button></div><div className="flex flex-wrap gap-3 text-sm"><span>{tr(names[stages.indexOf(detail.stage)])}</span><span>{detail.priority}</span>{categoriesFor(detail).map(c=><span key={c[0]} className="flex items-center gap-1"><span className="h-3 w-3 rounded-full" style={{backgroundColor:c[1]}}/>{c[0]}</span>)}</div><h3 className="font-semibold">{tr("Details")}</h3><RoadmapDescription value={detail.description||"—"}/>{admin&&<div className="flex gap-3"><button className={control} onClick={()=>{setDraft({...detail});setDetailId(null)}}>{tr("Edit / move")}</button><button className={control} onClick={()=>void copyTask(detail)}>{tr("Copy for ChatGPT")}</button></div>}</section></div>}
 {draft&&admin&&<form className="rounded-lg border bg-white p-4 space-y-3" onSubmit={e=>{e.preventDefault();void save()}}>
 <h2 className="font-semibold">{tr(draft.id?'Edit task':'New task')}</h2>
 <label className="block text-sm">{tr("Title")}<input required maxLength={300} className={control+' block w-full'} value={draft.title} onChange={e=>setDraft({...draft,title:e.target.value})}/></label>
 <label className="block text-sm">{tr("Public description")}<textarea className={control+' block w-full'} value={draft.description} onChange={e=>setDraft({...draft,description:e.target.value})}/></label>
 <label className="block text-sm">{tr("Stage")} <select className={control} value={draft.stage} onChange={e=>setDraft({...draft,stage:e.target.value as Task['stage']})}>{stages.map((s,i)=><option key={s} value={s}>{tr(names[i])}</option>)}</select></label>
 <label className="block text-sm">{tr("Priority")} <select className={control} value={draft.priority} onChange={e=>setDraft({...draft,priority:e.target.value})}>{['low','normal','high','urgent'].map(p=><option key={p}>{p}</option>)}</select></label>
 <fieldset className="space-y-2"><legend className="text-sm">Categories (up to 3)</legend><button type="button" className="text-xs underline" onClick={()=>setDraft({...draft,labels:draft.labels.filter(x=>!x.startsWith('roadmap-category:'))})}>Automatic assignment</button><div className="flex flex-wrap gap-3">{categories.map(c=>{const selected=categoriesFor(draft).map(x=>x[0]);const checked=selected.includes(c[0]);return <label key={c[0]} className="flex items-center gap-1 text-xs"><input type="checkbox" checked={checked} disabled={checked?selected.length===1:selected.length>=3} onChange={()=>{const next=checked?selected.filter(x=>x!==c[0]):[...selected,c[0]];setDraft({...draft,labels:[...draft.labels.filter(x=>!x.startsWith('roadmap-category:')),...next.map(x=>'roadmap-category:'+x)]})}}/><span className="h-3 w-3 rounded-full" style={{backgroundColor:c[1]}}/>{c[0]}</label>})}</div></fieldset>
 <label className="block text-sm">{tr("Order")} <input type="number" className={control} value={draft.position} onChange={e=>setDraft({...draft,position:Number(e.target.value)})}/></label>
 <label className="block text-sm"><input type="checkbox" checked={draft.published} onChange={e=>setDraft({...draft,published:e.target.checked})}/> Publish to players</label>
 {draft.id&&<section className="rounded border border-slate-300 p-3 space-y-2"><h3 className="font-semibold text-sm">{tr("Private administrator notes")}</h3><p className="text-xs text-slate-500">Never visible to players. Save separately from public task details.</p><textarea aria-label="Private administrator notes" className={control+' block w-full'} disabled={busy||noteStatus.startsWith('Loading')||noteStatus.startsWith('Unable to load')} value={notes[draft.id]??''} onChange={e=>setNotes(old=>({...old,[draft.id]:e.target.value}))}/><button type="button" className={control} disabled={busy||noteStatus.startsWith('Loading')||noteStatus.startsWith('Unable to load')} onClick={()=>void saveNotes()}>{tr("Save private notes")}</button><p role="status" className="text-xs">{noteStatus}</p></section>}
 <div className="flex gap-2"><button disabled={busy} className="rounded bg-slate-800 px-4 py-2 text-white">{tr("Save")}</button><button type="button" disabled={busy} className={control} onClick={()=>setDraft(null)}>{tr("Cancel")}</button>{draft.id&&draft.stage!=='archived'&&<button type="button" className={control} onClick={()=>setDraft({...draft,stage:'archived',published:false})}>{tr("Archive task")}</button>}</div>
 </form>}
 </section>
}
