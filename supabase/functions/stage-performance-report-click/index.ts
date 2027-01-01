// Private review endpoint. Do not deploy before database preflight and approval.
import { createClient } from 'npm:@supabase/supabase-js@2.57.4';
import { runLeasedReport } from '../../../src/stage-performance-report/runLeasedReport.mjs';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'};
const json=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json','Cache-Control':'no-store'}});
const uuid=(v:unknown):v is string=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
Deno.serve(async(req)=>{
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 if(req.method!=='POST')return json(405,{status:'method_not_allowed'});
 // Disabled by default, even if accidentally deployed.
 if(Deno.env.get('PPM_STAGE_REPORT_CLICK_ENABLED')!=='true')return json(503,{status:'disabled'});
 const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 const token=req.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1];
 if(!url||!anon||!service)return json(503,{status:'unconfigured'});
 if(!token||token.length>8192)return json(401,{status:'unauthorized'});
 try{
  const {data:{user},error}=await createClient(url,anon,{auth:{persistSession:false,autoRefreshToken:false}}).auth.getUser(token);
  if(error||!user||user.is_anonymous)return json(401,{status:'unauthorized'});
  const body=await req.json();
  if(!uuid(body?.stageId)||!uuid(body?.teamId))return json(400,{status:'invalid_request'});
  const client=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  const report=await runLeasedReport(async(name:string,args:Record<string,unknown>)=>{
    const {data,error}=await client.rpc(name,args);
    if(error)throw Error('worker_rpc_failed');
    return data;
  },{stageId:body.stageId,teamId:body.teamId,userId:user.id});
  return json(200,{status:report.status});
 }catch{return json(503,{status:'worker_unavailable'});}
});
