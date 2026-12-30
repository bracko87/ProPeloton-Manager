import { useEffect, useState, useRef, useMemo, type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { forumCopy } from '../i18n/forumCopy'
import { Link, useSearchParams } from 'react-router'
import { useAuth } from '../context/AuthProvider'
import { supabase } from '../lib/supabase'
import { forumPreview, createForumPreview } from './forumPreview'
import '../styles/ppm-forum.css'

type Category = {id:string;title:string;description:string;admin_only:boolean}
type Post = {id:string;author_id:string;author_name:string;body:string;created_at:string}
type Thread = Post & {category_id:string;title:string;pinned:boolean;locked:boolean;updated_at:string}
type Report = {id:string;thread_id:string;reply_id:string|null;reason:string;created_at:string}
function ForumAvatar({name,path}:{name:string;path:string|null}){
 const url = path && (/^https:\/\//i.test(path) || path.startsWith('data:image/svg+xml;base64,')) ? path : path ? supabase.storage.from('club-logos').getPublicUrl(path).data.publicUrl : null
 const [failed,setFailed]=useState(false)
 useEffect(()=>setFailed(false),[url])
 return <div className="ppm-forum-avatar">{url && !failed ? <img src={url} alt={name} onError={()=>setFailed(true)}/> : name.slice(0,1)}</div>
}
const imagePattern=/\[image:([0-9a-f-]{36}\/[0-9a-f-]{36}\.(?:png|jpg|webp))\]/g
function ForumAttachment({path,alt,preview=false}:{path:string;alt:string;preview?:boolean}){
 const {user}=useAuth()
 const [url,setUrl]=useState<string|null>(null)
 useEffect(()=>{let alive=true;setUrl(null);if(forumPreview || !user?.id || user.is_anonymous)return;void supabase.storage.from('ppm-forum-images').createSignedUrl(path,300).then(({data,error})=>{if(alive&&!error)setUrl(data?.signedUrl||null)});return()=>{alive=false}},[path,user?.id,user?.is_anonymous])
 if(!url)return <span>Attachment unavailable or loading</span>
 const img=<img className="ppm-forum-attachment" src={url} alt={alt} loading="lazy"/>
 return preview?img:<a href={url} target="_blank" rel="noopener noreferrer">{img}</a>
}
function ForumText({body}:{body:string}){
 let images=0
 return <p style={{whiteSpace:'pre-wrap',overflowWrap:'anywhere'}}>{body.split(/(\[image:[0-9a-f-]{36}\/[0-9a-f-]{36}\.(?:png|jpg|webp)\]|https?:\/\/[^\s<>]+|\*\*[^*\n]+\*\*|\*[^*\n]+\*|__[^\n]+?__)/g).map((part,i)=>{
 if(part.startsWith('[image:') && /^\[image:[0-9a-f-]{36}\/[0-9a-f-]{36}\.(png|jpg|webp)\]$/.test(part) && images++<3){return <ForumAttachment key={i} path={part.slice(7,-1)} alt="Forum attachment"/>}
 return /^https?:\/\//.test(part)?<a key={i} href={part} target="_blank" rel="noopener noreferrer nofollow">{part}</a>:part.startsWith('**')&&part.endsWith('**')?<strong key={i}>{part.slice(2,-2)}</strong>:part.startsWith('__')&&part.endsWith('__')?<u key={i}>{part.slice(2,-2)}</u>:part.startsWith('*')&&part.endsWith('*')?<em key={i}>{part.slice(1,-1)}</em>:part
 })}</p>
}
function ForumEditor({value,onChange,placeholder}:{value:string;onChange:(v:string)=>void;placeholder:string}){
 const ref=useRef<HTMLTextAreaElement>(null)
 const {user}=useAuth()
 const [uploading,setUploading]=useState(false)
 const [error,setError]=useState('')
 function format(mark:string){const el=ref.current;if(!el)return;const a=el.selectionStart,b=el.selectionEnd;const next=value.slice(0,a)+mark+value.slice(a,b)+mark+value.slice(b);if(next.length<=10000)onChange(next);el.focus()}
 async function attach(files:File[]){
 if(uploading || !user || user.is_anonymous)return
 if(forumPreview){setError('Image uploads disabled in local preview.');return}
 setError('')
 if(files.length+(value.match(imagePattern)||[]).length>3){setError('Maximum three images per post.');return}
 if(files.some(f=>f.size>1048576 || !['image/png','image/jpeg','image/webp'].includes(f.type))){setError('Use PNG, JPEG or WebP images up to 1 MB.');return}
 setUploading(true)
 let next=value
 try{for(const f of files){const ext=f.type==='image/png'?'png':f.type==='image/webp'?'webp':'jpg';const path=user.id+'/'+crypto.randomUUID()+'.'+ext;const token='\n[image:'+path+']';if(next.length+token.length>10000)throw Error('Message too long');const result=await supabase.storage.from('ppm-forum-images').upload(path,f,{contentType:f.type,upsert:false});if(result.error)throw result.error;next+=token;onChange(next)}}catch(e){setError((e as Error).message)}finally{setUploading(false)}
 }
 const fileRef=useRef<HTMLInputElement>(null)
 return <div className="ppm-forum-editor"><div className="ppm-forum-toolbar" role="toolbar" aria-label="Message formatting"><button type="button" title="Bold" aria-label="Bold" onClick={()=>format('**')}><strong>B</strong></button><button type="button" title="Italic" aria-label="Italic" onClick={()=>format('*')}><em>I</em></button><button type="button" title="Underline" aria-label="Underline" onClick={()=>format('__')}><u>U</u></button><span className="ppm-forum-tool-divider"/><button type="button" disabled={uploading} onClick={()=>fileRef.current?.click()} title="Attach image"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" aria-hidden="true"><rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="8" cy="8" r="1.5"/><path d="m3 17 5-5 4 4 4-6 5 7"/></svg> Image</button><input ref={fileRef} type="file" accept="image/png,image/jpeg,image/webp" multiple hidden disabled={uploading} onChange={e=>{void attach(Array.from(e.target.files || []));e.target.value=''}}/><span className="ppm-forum-tool-hint">Paste links or screenshots · 3 images, 1 MB each</span></div><textarea ref={ref} required maxLength={10000} placeholder={placeholder} value={value} readOnly={uploading} onChange={e=>onChange(e.target.value)} onPaste={e=>{const files=Array.from(e.clipboardData.files).filter(f=>f.type.startsWith('image/'));if(files.length){e.preventDefault();void attach(files)}}}/>{(value.match(imagePattern)||[]).length>0 && <div className="ppm-forum-attachment-preview">{(value.match(imagePattern)||[]).map((token,i)=><div key={i}><ForumAttachment path={token.slice(7,-1)} alt={'Attachment '+(i+1)} preview/><button type="button" title="Remove attachment" aria-label="Remove attachment" disabled={uploading} onClick={()=>onChange(value.replace(token,''))}>×</button></div>)}</div>}{uploading && <p role="status">Uploading image…</p>}{error && <p role="alert">{error}</p>}</div>
}
const size=20
function ForumLayout({children}:{children:ReactNode}){return <div className="w-full">{children}</div>}
export default function ForumPage(){
 const {i18n}=useTranslation()
 const tr=(key:string)=>forumCopy[i18n.resolvedLanguage || i18n.language]?.[key] || key
 const {user}=useAuth()
 const forumApi=useMemo(()=>forumPreview ? createForumPreview(user?.id || 'local') as unknown as typeof supabase : supabase,[user?.id])
 const [isAdmin,setIsAdmin]=useState(false)
 useEffect(()=>{let alive=true;setIsAdmin(false);if(user?.id && !user.is_anonymous)void forumApi.rpc('ppm_forum_is_admin_v1').then(({data,error})=>{if(alive&&!error)setIsAdmin(data===true)});return()=>{alive=false}},[user?.id,user?.is_anonymous])
 const canPost=Boolean(user && !user.is_anonymous)
 const [notifications,setNotifications]=useState(true)
 const [preferenceReady,setPreferenceReady]=useState(false)
 useEffect(()=>{setPreferenceReady(false);if(!user?.id || user.is_anonymous)return;let active=true;void forumApi.rpc('ppm_forum_notification_enabled_v1').then(({data,error})=>{if(active && !error){setNotifications(Boolean(data));setPreferenceReady(true)}else if(active && error){setError('Forum notification preferences unavailable: '+error.message)}});return()=>{active=false}},[user?.id,user?.is_anonymous])
 async function changeNotifications(enabled:boolean){
 setPreferenceReady(false)
 const {error}=await forumApi.rpc('ppm_forum_notification_set_v1',{p_enabled:enabled})
 if(error)setError(error.message);else{setNotifications(enabled);window.dispatchEvent(new Event('ppm-forum-read'))}
 setPreferenceReady(true)
 }
 const [params,setParams]=useSearchParams()
 const category=params.get('category') || ''
 const threadId=params.get('thread') || ''
 const [categories,setCategories]=useState<Category[]>([])
 const [stats,setStats]=useState<Record<string,{topics:number;replies:number;latest:Thread|null;activity:Post|null}>>({})
 const [topicStats,setTopicStats]=useState<Record<string,{replies:number;views:number;last:Post|null}>>({})
 const [threads,setThreads]=useState<Thread[]>([])
 const [thread,setThread]=useState<Thread|null>(null)
 const [replies,setReplies]=useState<Post[]>([])
 const [likes,setLikes]=useState<Record<string,{likes:number;liked:boolean}>>({})
 const [likeBusy,setLikeBusy]=useState(false)
 async function toggleLike(p:Post,reply:boolean){
 if(!canPost || likeBusy)return
 setLikeBusy(true)
 try{
 const result=await forumApi.rpc('ppm_forum_like_set_v1',{p_post_id:p.id,p_reply:reply,p_liked:!likes[p.id]?.liked})
 if(result.error)throw result.error
 const counts=await forumApi.rpc('ppm_forum_likes_v1',{p_thread_id:threadId})
 if(counts.error)throw counts.error
 setLikes(Object.fromEntries((counts.data || []).map((v:{post_id:string;likes:number;liked:boolean})=>[v.post_id,v])))
 }catch(e){setError((e as Error).message)}finally{setLikeBusy(false)}
 }
 const [avatars,setAvatars]=useState<Record<string,string|null>>({})
 const [reports,setReports]=useState<Report[]>([])
 const [page,setPage]=useState(0)
 const [total,setTotal]=useState(0)
 const [searchInput,setSearchInput]=useState('')
 const [search,setSearch]=useState('')
 useEffect(()=>{const timer=setTimeout(()=>{setSearch(searchInput);setPage(0)},350);return ()=>clearTimeout(timer)},[searchInput])
 const [title,setTitle]=useState('')
 const [body,setBody]=useState('')
 const [creating,setCreating]=useState(false)
 const [busy,setBusy]=useState(false)
 const [loading,setLoading]=useState(true)
 const [error,setError]=useState('')
 const [revision,setRevision]=useState(0)
 const [showReports,setShowReports]=useState(false)
 const [adminOpen,setAdminOpen]=useState(false)
 const [rulesOpen,setRulesOpen]=useState(false)
 const [dialog,setDialog]=useState<{kind:string;id?:string;name?:string;value:string;replyId?:string|null}|null>(null)
 async function submitDialog(){
 if(!dialog)return
 if(dialog.kind==='category'){
 const id=dialog.id || (dialog.name || '').toLowerCase().trim().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'').slice(0,60)
 if(!id)return
 await adminAction('category_save',{p_category:id,p_title:dialog.name || '',p_body:dialog.value})
 }else await write(dialog.kind,dialog.replyId ?? null,dialog.value)
 setDialog(null)
 }
 useEffect(()=>{setPage(0);setCreating(false);setBody('');setTitle('')},[category,threadId])
 useEffect(()=>{
 let alive=true
 if(!user?.id || user.is_anonymous){setLoading(false);return}
 setLoading(true);setError('');setThread(null)
 async function load(){
 try{
 const c=await forumApi.from('ppm_forum_categories').select('*').order('sort_order')
 if(c.error)throw c.error
 if(!alive)return
 setCategories(c.data || [])
 if(!category && !threadId){
 const entries=await forumApi.rpc('ppm_forum_category_stats_v1')
 if(entries.error)throw entries.error
 if(alive)setStats(Object.fromEntries((entries.data || []).map((v:any)=>[v.category_id,{topics:Number(v.topics),replies:Number(v.replies),latest:v.latest,activity:v.activity}])))
 }
 if(threadId){
 const t=await forumApi.from('ppm_forum_threads').select('*').eq('id',threadId).single()
 if(t.error)throw t.error
 const p=await forumApi.from('ppm_forum_replies').select('*',{count:'exact'}).eq('thread_id',threadId).order('created_at').order('id').range(page*size,(page+1)*size-1)
 if(p.error)throw p.error
 if(alive){setThread(t.data);setReplies(p.data || []);setTotal(p.count || 0)}
 const counts=await forumApi.rpc('ppm_forum_likes_v1',{p_thread_id:threadId})
 if(alive)setLikes(counts.error?{}:Object.fromEntries((counts.data || []).map((v:{post_id:string;likes:number;liked:boolean})=>[v.post_id,v])))
 const authors=[...new Set<string>([t.data.author_id,...(p.data || []).map((post:Post)=>post.author_id)])]
 const images=await forumApi.rpc('ppm_forum_author_avatars_v1',{p_author_ids:authors})
 if(alive)setAvatars(images.error?{}:Object.fromEntries((images.data || []).map((a:{author_id:string;image_path:string|null})=>[a.author_id,a.image_path])))
 if(canPost && alive && page===0)await forumApi.rpc('ppm_forum_record_view_v1',{p_thread_id:threadId})
 if(canPost && alive && (page+1)*size >= (p.count || 0)){
 const latest=(p.data || []).at(-1)?.created_at || t.data.created_at
 const marked=await forumApi.rpc('ppm_forum_mark_read_v1',{p_thread_id:threadId,p_read_at:latest})
 if(!marked.error)window.dispatchEvent(new Event('ppm-forum-read'))
 }
 }else{
 let q=forumApi.from('ppm_forum_threads').select('*',{count:'exact'}).order('pinned',{ascending:false}).order('updated_at',{ascending:false}).order('id')
 if(category)q=q.eq('category_id',category)
 if(search.trim())q=q.ilike('title','%'+search.trim()+'%')
 const t=await q.range(page*size,(page+1)*size-1)
 if(t.error)throw t.error
 if(alive){setThreads(t.data || []);setTotal(t.count || 0)}
 const details=await forumApi.rpc('ppm_forum_topic_stats_v1',{p_ids:(t.data || []).map((topic:Thread)=>topic.id)})
 if(details.error)throw details.error
 if(alive)setTopicStats(Object.fromEntries((details.data || []).map((v:any)=>[v.topic_id,{replies:Number(v.replies),views:Number(v.views),last:v.last_reply}])))
 }
 if(isAdmin && showReports){
 const r=await forumApi.from('ppm_forum_reports').select('*').order('created_at',{ascending:false}).limit(100)
 if(r.error)throw r.error
 if(alive)setReports(r.data || [])
 }
 }catch(e){if(alive)setError((e as Error).message || 'Unable to load forum')}
 finally{if(alive)setLoading(false)}
 }
 void load();return()=>{alive=false}
 },[category,threadId,page,search,revision,isAdmin,showReports,user?.id,user?.is_anonymous])
 async function write(action:string,replyId:string|null=null,content:string|null=null){
 if(!canPost || busy)return
 setBusy(true);setError('')
 try{
 const {data,error}=await forumApi.rpc('ppm_forum_write_v1',{p_action:action,p_id:threadId || null,p_category:category || null,p_title:title || null,p_body:content ?? body,p_reply_id:replyId})
 if(error)throw error
 if(action==='create')setParams({category,thread:data})
 else if(action==='delete' && !replyId)setParams({category:thread?.category_id || category})
 setBody('');setTitle('');setCreating(false);setRevision(v=>v+1);
 }catch(e){setError((e as Error).message || 'Unable to save')}
 finally{setBusy(false)}
 }
 async function adminAction(action:string,args:Record<string,string>){
 if(!isAdmin || busy)return
 setBusy(true);setError('')
 try{
 const result=await forumApi.rpc('ppm_forum_write_v1',{p_action:action,...args})
 if(result.error)throw result.error
 setRevision(v=>v+1)
 }catch(e){setError((e as Error).message)}finally{setBusy(false)}
 }
 function saveCategory(c?:Category){setDialog({kind:'category',id:c?.id,name:c?.title || '',value:c?.description || ''})}
 const current=categories.find(c=>c.id===category)
 function postActions(p:Post,replyId:string|null){
 return <div className="ppm-forum-actions ppm-forum-inline-actions">
 <button className="ppm-forum-like" type="button" aria-pressed={!!likes[p.id]?.liked} disabled={!canPost || p.author_id===user?.id || likeBusy} onClick={()=>void toggleLike(p,!!replyId)}>{likes[p.id]?.liked?'👍 Unlike':'👍 Like'} · {likes[p.id]?.likes || 0}</button>
 {canPost && (isAdmin || (p.author_id===user?.id && !thread?.locked)) && <button disabled={busy} onClick={()=>setDialog({kind:'edit',value:p.body,replyId})}>{tr("Edit")}</button>}
 {canPost && p.author_id!==user?.id && <button disabled={busy} onClick={()=>setDialog({kind:'report',value:'',replyId})}>{tr("Report")}</button>}
 {canPost && (isAdmin || (replyId && p.author_id===user?.id)) && <button disabled={busy} onClick={()=>setDialog({kind:'delete',value:'',replyId})}>{tr("Remove")}</button>}
 </div>
 }
 if(!user || user.is_anonymous)return <ForumLayout><p>Forum access is available only to registered managers. <Link to="/register">Register</Link></p></ForumLayout>
 return <ForumLayout>
 <div className="ppm-forum">
 {forumPreview && <p role="status">LOCAL PREVIEW — sample data only; simulated administrator</p>}
 <section className="ppm-forum-panel">
 <header className="ppm-forum-heading"><div><span className="ppm-forum-eyebrow">Community</span><h2>{tr("Forum")}</h2><p>Discuss ProPeloton Manager with other players.</p></div>{user && !user.is_anonymous && <label className="ppm-forum-preference"><span><input type="checkbox" checked={notifications} disabled={!preferenceReady} onChange={e=>void changeNotifications(e.target.checked)}/> Forum notifications</span><small>Notify me about new topics and replies.</small></label>}</header>
 <nav className="ppm-forum-actions"><Link to="/dashboard/forum">{tr("All categories")}</Link><a href="https://discord.gg/BpgqTXsjAW" target="_blank" rel="noopener noreferrer">{tr("Discord community")}</a><button type="button" onClick={()=>setRulesOpen(v=>!v)}>{tr("Forum rules")}</button>{current && <Link to={'/dashboard/forum?category='+current.id}>{tr(current.title)}</Link>}{isAdmin && <><button onClick={()=>setAdminOpen(v=>!v)}>{tr("Forum administration")}</button>{adminOpen && <><button onClick={()=>setShowReports(v=>!v)}>{tr("Moderation reports")}</button><button disabled={busy} onClick={()=>saveCategory()}>{tr("Add category")}</button>{current && <button disabled={busy} onClick={()=>saveCategory(current)}>{tr("Edit category")}</button>}</>}</>}</nav>
 {rulesOpen && <section className="ppm-forum-board" style={{padding:16}}><h2>{tr("Official forum rules")}</h2><ol><li>Respect other players. No harassment, insults or discrimination.</li><li>Keep discussions in the appropriate category.</li><li>No spam, unauthorized advertising or malicious links.</li><li>Do not share private information or inappropriate images.</li><li>Administrators may remove content that violates these rules.</li></ol><button onClick={()=>setRulesOpen(false)}>{tr("Close rules")}</button></section>}
 {!canPost && <p>Register a permanent manager account to create topics and reply. <Link to={user?.is_anonymous ? "/register" : "/register"}>Register</Link></p>}
 {error && <p role="alert">{error}</p>}
 {isAdmin && showReports && <section><h3>Reports (latest 100)</h3>{reports.map(r=><p key={r.id}><Link to={'/dashboard/forum?thread='+r.thread_id}>View thread</Link> · {r.reason} {r.reply_id && ' · Reply report'} <button disabled={busy} onClick={()=>adminAction('report_resolve',{p_id:r.id})}>Resolve</button></p>)}{!reports.length && <p>No reports.</p>}</section>}
 {!threadId && !category && <div className="ppm-forum-index">{[
 {name:'Official information',ids:['announcements']},
 {name:'ProPeloton Manager community',ids:['general','races','recruitment']},
 {name:'Support & feedback',ids:['help','suggestions','bugs']},
 {name:'Other discussions',ids:['off-topic']}
 ].concat([{name:'Additional forums',ids:categories.filter(c=>!['announcements','general','races','recruitment','help','suggestions','bugs','off-topic'].includes(c.id)).map(c=>c.id)}]).filter(g=>categories.some(c=>g.ids.includes(c.id))).map(g=><section className="ppm-forum-board" key={tr(g.name)}><h3>{g.name}</h3><div className="ppm-forum-row ppm-forum-column-head"><span>{tr("Forum")}</span><span>{tr("Topics")}</span><span>{tr("Replies")}</span><span>{tr("Latest activity")}</span></div>{categories.filter(c=>g.ids.includes(c.id)).map(c=><div className="ppm-forum-row" key={c.id}><Link className="ppm-forum-name" to={'/dashboard/forum?category='+c.id}><span className="ppm-forum-symbol" aria-hidden="true">▤</span><div><strong>{tr(c.title)}</strong><small>{tr(c.description)}</small></div></Link><span className="ppm-forum-count">{stats[c.id]?.topics ?? '—'}</span><span className="ppm-forum-count">{stats[c.id]?.replies ?? '—'}</span><div className="ppm-forum-latest">{stats[c.id]?.latest ? <><Link to={'/dashboard/forum?category='+c.id+'&thread='+stats[c.id].latest!.id}>{stats[c.id].latest!.title}</Link><small>{stats[c.id].activity?.author_name} · {stats[c.id].activity && new Date(stats[c.id].activity!.created_at).toLocaleString()}</small></> : <small>{tr("No discussions yet")}</small>}</div></div>)}</section>)}</div>}
 {!threadId && <><div className="ppm-forum-actions"><h3>{current ? tr(current.title) : tr('Latest discussions')}</h3>{canPost && current && (!current.admin_only || isAdmin) && <button onClick={()=>setCreating(v=>!v)}>{tr("New topic")}</button>}</div>
 <input aria-label={tr("Search topics")} placeholder={tr("Search topics")} value={searchInput} onChange={e=>setSearchInput(e.target.value)}/>
 {creating && <form onSubmit={e=>{e.preventDefault();void write('create')}}><input required minLength={3} maxLength={160} placeholder={tr("Topic title")} value={title} onChange={e=>setTitle(e.target.value)}/><ForumEditor placeholder={tr("Your message")} value={body} onChange={setBody}/><button disabled={busy}>{tr("Publish topic")}</button></form>}
 {!loading && !threads.length && <p>{tr("No discussions yet.")}</p>}
 {threads.length>0 && <div className="ppm-forum-board ppm-forum-topic-list"><div className="ppm-forum-row ppm-forum-column-head"><span>Topic / Published</span><span>{tr("Replies")}</span><span>{tr("Views")}</span><span>{tr("Last reply")}</span></div>{threads.map(t=><div className="ppm-forum-row" key={t.id}><Link className="ppm-forum-name" to={'/dashboard/forum?category='+t.category_id+'&thread='+t.id}><span className="ppm-forum-symbol">▤</span><div><strong>{t.pinned?'Pinned · ':''}{t.locked?'Locked · ':''}{t.title}</strong><small>{t.author_name} · {new Date(t.created_at).toLocaleString()}</small></div></Link><span className="ppm-forum-count">{topicStats[t.id]?.replies ?? '—'}</span><span className="ppm-forum-count">{(topicStats[t.id]?.views ?? -1)<0?'—':topicStats[t.id].views}</span><div className="ppm-forum-latest">{topicStats[t.id]?.last ? <><strong>{topicStats[t.id].last!.author_name}</strong><small>{new Date(topicStats[t.id].last!.created_at).toLocaleString()}</small></>:<small>{tr("No replies yet")}</small>}</div></div>)}</div>}</>}
 {threadId && thread && <><h2>{thread.title}</h2>{isAdmin && <div className="ppm-forum-actions"><button disabled={busy} onClick={()=>void write('pin')}>{thread.pinned?'Unpin':'Pin'}</button><button disabled={busy} onClick={()=>void write('lock')}>{thread.locked?'Unlock':'Lock'}</button></div>}
 <article className="ppm-forum-post ppm-forum-message"><aside><ForumAvatar name={thread.author_name} path={avatars[thread.author_id] || null}/><strong>{thread.author_name}</strong></aside><div><small>{new Date(thread.created_at).toLocaleString()}</small><ForumText body={thread.body}/>{postActions(thread,null)}</div></article>
 {replies.map(p=><article className="ppm-forum-post ppm-forum-message" key={p.id}><aside><ForumAvatar name={p.author_name} path={avatars[p.author_id] || null}/><strong>{p.author_name}</strong></aside><div><small>{new Date(p.created_at).toLocaleString()}</small><ForumText body={p.body}/>{postActions(p,p.id)}</div></article>)}
 {canPost && (!thread.locked || isAdmin) && <form className="ppm-forum-reply-box" onSubmit={e=>{e.preventDefault();void write('reply')}}><h3>{tr("Write a reply")}</h3><ForumEditor placeholder={tr("Write a reply")} value={body} onChange={setBody}/><button disabled={busy}>{tr("Post reply")}</button></form>}
 {thread.locked && <p>{tr("This thread is locked.")}</p>}</>}
 {loading && <p role="status">{tr("Loading forum…")}</p>}
 {total>size && <div className="ppm-forum-actions"><button disabled={page===0 || loading} onClick={()=>setPage(v=>v-1)}>{tr("Previous")}</button><span>Page {page+1} of {Math.ceil(total/size)}</span><button disabled={(page+1)*size>=total || loading} onClick={()=>setPage(v=>v+1)}>{tr("Next")}</button></div>}
 {dialog && <div className="ppm-forum-dialog-backdrop"><section className="ppm-forum-dialog" role="dialog" aria-modal="true" aria-label="Forum action"><h2>{dialog.kind==='category'?'Forum category':dialog.kind==='edit'?'Edit post':dialog.kind==='report'?'Report post':'Delete post'}</h2><form onSubmit={e=>{e.preventDefault();void submitDialog()}}>{dialog.kind==='category' && <label>Category title<input required maxLength={100} value={dialog.name || ''} onChange={e=>setDialog({...dialog,name:e.target.value})}/></label>}{dialog.kind==='delete'?<p>Permanently delete this post?</p>:<label>{dialog.kind==='category'?'Description':dialog.kind==='report'?'Reason':'Message'}<textarea required maxLength={dialog.kind==='category'?500:dialog.kind==='report'?1000:10000} value={dialog.value} onChange={e=>setDialog({...dialog,value:e.target.value})}/></label>}<div className="ppm-forum-actions"><button type="submit" disabled={busy}>{dialog.kind==='delete'?'Delete':'Save'}</button><button type="button" onClick={()=>setDialog(null)}>{tr("Cancel")}</button></div></form></section></div>}
 </section></div></ForumLayout>
}
