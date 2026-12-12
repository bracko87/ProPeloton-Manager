// Arena-Top100 default postback: only a valid, successful provider event may settle an intent.
import { createClient } from 'npm:@supabase/supabase-js@2.49.4'
const reply=(status:number,body:unknown)=>Response.json(body,{status,headers:{'Cache-Control':'no-store'}})
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i
function equal(a:string,b:string){let d=a.length^b.length;for(let i=0;i<Math.max(a.length,b.length);i++)d|=(a.charCodeAt(i)||0)^(b.charCodeAt(i)||0);return d===0}
Deno.serve(async req=>{
 if(!['GET','POST'].includes(req.method))return reply(405,{status:'method'})
 const secret=Deno.env.get('COMMUNITY_ARENA_CALLBACK_SECRET')
 if(Deno.env.get('COMMUNITY_ARENA_ENABLED')!=='true'||!secret||secret==='TEST')return reply(503,{status:'disabled'})
 let params=new URL(req.url).searchParams
 if(req.method==='POST'){
  const raw=await req.text();if(raw.length>2048)return reply(413,{status:'size'})
  params=new URLSearchParams(raw)
 }
 if(!equal(params.get('secret')||'',secret))return reply(401,{status:'unauthorized'})
 const token=params.get('userid')||''
 if(!uuid.test(token))return reply(400,{status:'invalid_token'})
 if(params.get('voted')!=='1')return reply(200,{status:'not_counted'})
 const url=Deno.env.get('SUPABASE_URL'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
 if(!url||!service)return reply(503,{status:'configuration'})
 const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}})
 const {data,error}=await db.rpc('apply_verified_community_vote_v1',{p_provider:'arena_top100',p_event_id:'arena:'+token,p_token:token})
 if(error)return reply(503,{status:'retry'})
 if(['verified','duplicate'].includes(data?.status)){
    const intent=await db.from('community_vote_intents').select('user_id').eq('token',token).eq('provider','arena_top100').maybeSingle()
    if(intent.data?.user_id){
      const premium=await db.rpc('redeem_community_vote_premium_v1',{p_user:intent.data.user_id})
      if(premium.error)console.error('community premium redemption deferred',premium.error.code)
      const notifications=await db.rpc('flush_community_vote_notifications_v1',{p_user:intent.data.user_id})
      if(notifications.error)console.error('community notifications deferred',notifications.error.code)
    }
  }
  return reply(200,data)
})
