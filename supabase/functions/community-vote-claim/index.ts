import { createClient } from 'npm:@supabase/supabase-js@2.49.4'
const providers=new Set(['vote4us','webgamejp','browsergamestop','webgamecharts','browsermmorpg','arena_top100'])
Deno.serve(async req=>{
 const origin=req.headers.get('origin')||''
 const allowed=(Deno.env.get('COMMUNITY_CLAIM_ORIGINS')||'').split(',').map(s=>s.trim()).filter(Boolean)
 if(origin&&!allowed.includes(origin)) return new Response(null,{status:403})
 const headers={'Cache-Control':'no-store','Access-Control-Allow-Origin':origin||'null','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'}
 const reply=(status:number,body:unknown)=>Response.json(body,{status,headers})
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers})
 if(req.method!=='POST')return reply(405,{status:'method'})
 if(Deno.env.get('COMMUNITY_SELF_CLAIM_ENABLED')!=='true')return reply(503,{status:'disabled'})
 const jwt=req.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1]
 const url=Deno.env.get('SUPABASE_URL'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
 if(!jwt)return reply(401,{status:'unauthorized'})
 if(!url||!service)return reply(503,{status:'configuration'})
 const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}})
 const {data:{user},error:authError}=await db.auth.getUser(jwt)
 if(authError||!user||user.is_anonymous||!user.email_confirmed_at)return reply(403,{status:'ineligible'})
 let body
 try{const raw=await req.text();if(raw.length>1024)return reply(413,{status:'size'});body=JSON.parse(raw)}catch{return reply(400,{status:'invalid'})}
 if(!body||!providers.has(body.provider))return reply(400,{status:'invalid_provider'})
 let result
 if(body.action==='start')result=await db.rpc('start_community_vote_claim_v1',{p_user:user.id,p_provider:body.provider})
 else if(body.action==='claim'&&body.confirmed===true&&typeof body.token==='string'&&/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(body.token)){
 result=await db.rpc('apply_verified_community_vote_v1',{p_provider:body.provider,p_event_id:'self:'+body.token,p_token:body.token,p_claim_user:user.id})
 }else return reply(400,{status:'invalid_action'})
 if(result.error){console.error('community claim failed',result.error.code);return reply(503,{status:'retry'})}
 return reply(200,result.data)
})
