// Explicit localhost-only preview. Never enabled on a deployed hostname.
export const forumPreview = typeof window !== 'undefined' && ['localhost','127.0.0.1'].includes(window.location.hostname) && new URLSearchParams(window.location.search).get('forumPreview') === '1'
const key='ppm-forum-preview-v1'
const categories=[['announcements','Official Announcements','Official news and updates'],['general','General Discussion','Discuss the game'],['help','Help & Questions','Ask other players for help'],['suggestions','Suggestions & Ideas','Share your ideas'],['bugs','Bug Reports','Discuss game issues'],['races','Race & Tactics','Discuss race results and tactics'],['recruitment','Team Recruitment','Discuss team recruitment'],['off-topic','Off Topic','Other community discussions']].map(([id,title,description],i)=>({id,title,description,sort_order:i,admin_only:i===0}))
export function createForumPreview(uid:string){
 const now=()=>new Date().toISOString()
 const seed=()=>({categories,threads:categories.map((c,i)=>({id:'preview-'+i,category_id:c.id,title:['Welcome to the community','Introduce your cycling team','How does training work?','Ideas for next season','Report a display issue','Mountain stage tactics','Looking for new managers','Weekend cycling discussion'][i],body:'This is a local sample discussion. No data is sent to the live game.',author_id:'sample-manager',author_name:'Demo Cycling Manager',created_at:now(),updated_at:now(),pinned:i===0,locked:false})),replies:[] as any[],reports:[] as any[],likes:{} as Record<string,boolean>,notifications:true})
 let db:ReturnType<typeof seed>
 try{db=JSON.parse(localStorage.getItem(key+uid)||'null')||seed()}catch{db=seed()}
 const save=()=>localStorage.setItem(key+uid,JSON.stringify(db))
 const ok=(data:any=null,count?:number)=>({data,error:null,count})
 const fail=(message:string)=>({data:null,error:{message}})
 const posts=(id:string)=>db.replies.filter(r=>r.thread_id===id)
 return {
 from(table:string){
 let rows:any[]=[...((db as any)[table.replace('ppm_forum_','')]||[])];let single=false;let start=0,end=Infinity
 const q:any={select:()=>q,order:()=>q,eq:(k:string,v:any)=>{rows=rows.filter(r=>r[k]===v);return q},ilike:(k:string,v:string)=>{rows=rows.filter(r=>String(r[k]).toLowerCase().includes(v.replace(/%/g,'').toLowerCase()));return q},range:(a:number,b:number)=>{start=a;end=b+1;return q},limit:(n:number)=>{end=n;return q},single:()=>{single=true;return q},then:(resolve:any,reject:any)=>Promise.resolve(ok(single?rows[0]||null:rows.slice(start,end),rows.length)).then(resolve,reject)}
 return q
 },
 async rpc(name:string,a:any={}){
 const t=db.threads.find(t=>t.id===a.p_id)
 switch(name){
 case 'ppm_forum_is_admin_v1':return ok(true)
 case 'ppm_forum_notification_enabled_v1':return ok(db.notifications)
 case 'ppm_forum_notification_set_v1':db.notifications=a.p_enabled;save();return ok()
 case 'ppm_forum_category_stats_v1':return ok(db.categories.map(c=>{const ts=db.threads.filter(t=>t.category_id===c.id);return {category_id:c.id,topics:ts.length,replies:ts.reduce((n,t)=>n+posts(t.id).length,0),latest:ts[0]||null,activity:ts[0]||null}}))
 case 'ppm_forum_topic_stats_v1':return ok(db.threads.filter(t=>a.p_ids.includes(t.id)).map(t=>({topic_id:t.id,replies:posts(t.id).length,views:12,last_reply:posts(t.id).at(-1)||null})))
 case 'ppm_forum_likes_v1':return ok([a.p_thread_id,...posts(a.p_thread_id).map(p=>p.id)].map(id=>({post_id:id,likes:db.likes[id]?1:0,liked:!!db.likes[id]})))
 case 'ppm_forum_like_set_v1':db.likes[a.p_post_id]=a.p_liked;save();return ok()
 case 'ppm_forum_author_avatars_v1':return ok([])
 case 'ppm_forum_record_view_v1':case 'ppm_forum_mark_read_v1':return ok()
 case 'ppm_forum_write_v1':{
 const id=crypto.randomUUID(),post={id,author_id:uid,author_name:'Local test manager',body:a.p_body||'',created_at:now()}
 switch(a.p_action){
 case 'create':db.threads.unshift({...post,category_id:a.p_category,title:a.p_title,updated_at:now(),pinned:false,locked:false});save();return ok(id)
 case 'reply':if(!t||t.locked)return fail('Thread locked or missing');db.replies.push({...post,thread_id:t.id});break
 case 'edit':{const p=a.p_reply_id?db.replies.find(r=>r.id===a.p_reply_id):t;if(p)p.body=a.p_body;break}
 case 'delete':if(a.p_reply_id)db.replies=db.replies.filter(r=>r.id!==a.p_reply_id);else{db.threads=db.threads.filter(r=>r.id!==a.p_id);db.replies=db.replies.filter(r=>r.thread_id!==a.p_id)}break
 case 'pin':case 'unpin':if(t)t.pinned=a.p_action==='pin';break
 case 'lock':case 'unlock':if(t)t.locked=a.p_action==='lock';break
 case 'report':db.reports.push({id,thread_id:a.p_id,reply_id:a.p_reply_id,reason:a.p_body,created_at:now()});break
 case 'category_save':{const c=db.categories.find(c=>c.id===a.p_category);if(c){c.title=a.p_title;c.description=a.p_body}else db.categories.push({id:a.p_category,title:a.p_title,description:a.p_body,sort_order:db.categories.length,admin_only:false});break}
 default:return fail('Preview action not implemented: '+a.p_action)
 }save();return ok(id)}
 default:return fail('Preview RPC not implemented: '+name)
 }
 }
 }
}
