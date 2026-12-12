// Browser Game Radar trusted callback receiver. Disabled unless explicitly configured.
// Deploy with gateway JWT verification disabled only after staging tests; HMAC authenticates the sender.
import { createClient } from 'npm:@supabase/supabase-js@2.49.4'
const encoder = new TextEncoder()
const reply = (status: number, body: unknown) => Response.json(body, { status, headers: {'Cache-Control':'no-store'} })
function equalHex(a:string,b:string) {
  if (!/^[a-f0-9]{64}$/.test(a) || !/^[a-f0-9]{64}$/.test(b)) return false
  let diff=0
  for(let i=0;i<64;i++) diff |= a.charCodeAt(i)^b.charCodeAt(i)
  return diff===0
}
Deno.serve(async req => {
  if(req.method!=='POST') return reply(405,{status:'method'})
  const secret=Deno.env.get('COMMUNITY_RADAR_CALLBACK_SECRET')
  if(Deno.env.get('COMMUNITY_RADAR_ENABLED')!=='true'||!secret||secret.length<32) return reply(503,{status:'disabled'})
  const ts=req.headers.get('x-vote-timestamp')||''
  const sig=req.headers.get('x-vote-signature')||''
  if(!/^\d{10}$/.test(ts)||Math.abs(Date.now()/1000-Number(ts))>300) return reply(401,{status:'timestamp'})
  const raw=await req.text()
  if(raw.length>2048) return reply(413,{status:'size'})
  const key=await crypto.subtle.importKey('raw',encoder.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['sign'])
  const digest=await crypto.subtle.sign('HMAC',key,encoder.encode(ts+'.'+raw))
  const hex=Array.from(new Uint8Array(digest),v=>v.toString(16).padStart(2,'0')).join('')
  if(!equalHex(sig,hex)) return reply(401,{status:'signature'})
  let event
  try {event=JSON.parse(raw)} catch {return reply(400,{status:'json'})}
  if(!event||event.game!=='propeloton-manager'||event.status!=='accepted'||typeof event.token!=='string'||!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(event.token)||typeof event.event_id!=='string'||!/^[a-zA-Z0-9_:-]{1,128}$/.test(event.event_id)) return reply(400,{status:'invalid_event'})
  const url=Deno.env.get('SUPABASE_URL'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if(!url||!service) return reply(503,{status:'configuration'})
  const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}})
  const {data,error}=await db.rpc('apply_verified_community_vote_v1',{p_provider:'browsergameradar',p_event_id:event.event_id,p_token:event.token})
  if(error){console.error('community vote processing failed',error.code);return reply(503,{status:'retry'})}
  if(['verified','duplicate'].includes(data?.status)){
    const intent=await db.from('community_vote_intents').select('user_id').eq('token',event.token).eq('provider','browsergameradar').maybeSingle()
    if(intent.data?.user_id){
      const premium=await db.rpc('redeem_community_vote_premium_v1',{p_user:intent.data.user_id})
      if(premium.error)console.error('community premium redemption deferred',premium.error.code)
      const notifications=await db.rpc('flush_community_vote_notifications_v1',{p_user:intent.data.user_id})
      if(notifications.error)console.error('community notifications deferred',notifications.error.code)
    }
  }
  return reply(200,data)
})
