import { createClient } from 'npm:@supabase/supabase-js@2.49.4'
const providers=new Set(['vote4us','webgamejp','browsergamestop','onlinesportmanagers','browsermmorpg','arena_top100','browsergameradar'])
Deno.serve(async req=>{
 const origin=req.headers.get('origin')||''
 const allowed=['https://propelotonmanager.com','https://www.propelotonmanager.com',...(Deno.env.get('COMMUNITY_CLAIM_ORIGINS')||'').split(',').map(s=>s.trim()).filter(Boolean)]
 if(origin&&!allowed.includes(origin)) return new Response(null,{status:403})
 const headers={'Cache-Control':'no-store','Access-Control-Allow-Origin':origin||'null','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'}
 const reply=(status:number,body:unknown)=>Response.json(body,{status,headers})
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers})
 if(req.method!=='POST')return reply(405,{status:'method'})
 const jwt=req.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1]
 const url=Deno.env.get('SUPABASE_URL'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
 if(!jwt)return reply(401,{status:'unauthorized'})
 if(!url||!service)return reply(503,{status:'configuration'})
 const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}})
 const {data:rollout,error:rolloutError}=await db.from('community_vote_rollout').select('enabled').eq('id',true).maybeSingle()
 if(rolloutError||!rollout?.enabled)return reply(503,{status:'disabled'})
 const {data:{user},error:authError}=await db.auth.getUser(jwt)
 if(authError||!user||user.is_anonymous||!user.email_confirmed_at)return reply(403,{status:'ineligible'})
 let body
 try{const raw=await req.text();if(raw.length>1024)return reply(413,{status:'size'});body=JSON.parse(raw)}catch{return reply(400,{status:'invalid'})}
 if(!body||typeof body!=='object')return reply(400,{status:'invalid'})
 if(body.action==='enroll'){
  if(body.accepted!==true)return reply(400,{status:'consent_required'})
  const result=await db.rpc('enroll_community_vote_v1',{p_user:user.id})
  if(result.error)return reply(503,{status:'retry'})
  await db.rpc('flush_community_vote_notifications_v1',{p_user:user.id})
  return reply(200,{status:'enrolled'})
 }
 if(body.action==='redeem_premium'){
  const result=await db.rpc('redeem_community_vote_premium_v1',{p_user:user.id})
  if(result.error)return reply(503,{status:'retry'})
  return reply(200,result.data)
 }
 if(body.action==='status'){
  const notices=await db.rpc('flush_community_vote_notifications_v1',{p_user:user.id})
  if(notices.error)console.error('community notification delivery deferred',notices.error.code)
  const {data,error}=await db.from('community_vote_balances').select('accepted_at,suspended,last_completed,cycle_day,streak,pending_coins,monthly_paid').eq('user_id',user.id).maybeSingle()
  if(error)return reply(503,{status:'retry'})
  const today=new Date().toISOString().slice(0,10)
  const yesterday=new Date(Date.now()-86400000).toISOString().slice(0,10)
  const expired=!!data?.last_completed&&data.last_completed<yesterday
  const events=await db.from('community_vote_events').select('provider,confirmation_method').eq('user_id',user.id).gte('received_at',today+'T00:00:00Z')
  if(events.error)return reply(503,{status:'retry'})
  // Retry queued vouchers on return visits, including after a paid subscription expires.
  if(data&&!data.suspended){
   const premium=await db.rpc('redeem_community_vote_premium_v1',{p_user:user.id})
   if(premium.error)console.error('community premium redemption deferred',premium.error.code)
  }
  const config=await db.from('community_vote_providers').select('provider,enabled,self_claim_allowed').eq('enabled',true)
  if(config.error)return reply(503,{status:'retry'})
  const vouchers=await db.from('community_vote_premium_entitlements').select('completed_day,starts_at,ends_at').eq('user_id',user.id)
  if(vouchers.error)return reply(503,{status:'retry'})
  const optional=await db.rpc('community_vote_optional_rating_v1',{p_user:user.id,p_action:'status'})
  if(optional.error)return reply(503,{status:'retry'})
  const pending=await db.from('community_vote_intents').select('provider,token,created_at,expires_at').eq('user_id',user.id).gte('created_at',today+'T00:00:00Z').gt('expires_at',new Date().toISOString()).order('created_at',{ascending:false})
  if(pending.error)return reply(503,{status:'retry'})
  const completedProviders=new Set((events.data??[]).map(e=>e.provider))
  const pendingIntents=(pending.data??[]).filter(i=>i.provider!=='onlinesportmanagers'&&!completedProviders.has(i.provider)).map(i=>({provider:i.provider,token:i.token,claim_after:new Date(Date.parse(i.created_at)+30000).toISOString(),expires_at:i.expires_at}))
  return reply(200,{optionalRating:optional.data,pendingIntents,providers:config.data??[],premiumVouchers:vouchers.data??[],status:'ok',enrolled:!!data,suspended:data?.suspended??false,cycle:expired?0:data?.cycle_day??0,streak:expired?0:data?.streak??0,pendingCoins:expired?0:data?.pending_coins??0,monthlyPaid:expired?0:data?.monthly_paid??0,completed:events.data??[]})
 }
 if(body.provider==='onlinesportmanagers'){
  if(body.action!=='start'&&!(body.action==='claim'&&body.confirmed===true&&typeof body.token==='string'&&/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(body.token)))return reply(400,{status:'invalid_action'})
  const optional=await db.rpc('community_vote_optional_rating_v1',{p_user:user.id,p_action:body.action,p_token:body.action==='claim'?body.token:null})
  if(optional.error)return reply(503,{status:'retry'})
  return reply(200,optional.data)
 }
 if(!providers.has(body.provider))return reply(400,{status:'invalid_provider'})
 let result
 if(body.action==='start')result=await db.rpc('start_community_vote_claim_v1',{p_user:user.id,p_provider:body.provider})
 else if(body.action==='claim'&&body.confirmed===true&&typeof body.token==='string'&&/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(body.token)){
 result=await db.rpc('apply_verified_community_vote_v1',{p_provider:body.provider,p_event_id:'self:'+body.token,p_token:body.token,p_claim_user:user.id})
 }else return reply(400,{status:'invalid_action'})
 if(result.error){console.error('community claim failed',result.error.code);return reply(503,{status:'retry'})}
 // A settlement is already committed; redemption is retryable and never replays Coins.
 if(body.action==='claim'&&['verified','self_confirmed','duplicate'].includes(result.data?.status)){
  const premium=await db.rpc('redeem_community_vote_premium_v1',{p_user:user.id})
  if(premium.error)console.error('community premium redemption deferred',premium.error.code)
  await db.rpc('flush_community_vote_notifications_v1',{p_user:user.id})
  return reply(200,{...result.data,premium:premium.error?{status:'retry'}:premium.data})
 }
 return reply(200,result.data)
})
