import { createClient } from 'npm:@supabase/supabase-js@2.57.4';
import { runLeasedReport } from '../../../src/stage-performance-report/runLeasedReport.mjs';

const json=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Cache-Control':'no-store'}});
Deno.serve(async(req)=>{
 if(req.method!=='POST')return json(405,{status:'method_not_allowed'});
 const secret=Deno.env.get('PPM_STAGE_REPORT_WORKER_SECRET');
 const url=Deno.env.get('SUPABASE_URL');
 const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 if(!secret||!url||!key)return json(503,{status:'unconfigured'});
 const provided=req.headers.get('x-stage-report-worker-secret')??'';
 if(provided.length>1024)return json(401,{status:'unauthorized'});
 const digest=async(s:string)=>new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));
 const a=await digest(secret),b=await digest(provided);
 let diff=0;for(let i=0;i<a.length;i++)diff|=a[i]^b[i];
 if(diff!==0)return json(401,{status:'unauthorized'});
 const client=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 try{
 const result=await runLeasedReport(async(name:string,args:Record<string,unknown>)=>{
 const {data,error}=await client.rpc(name,args);
 if(error)throw new Error('worker_rpc_failed');
 return data;
 });
 return json(200,{status:result.status});
 }catch{
 return json(503,{status:'worker_unavailable'});
 }
});
