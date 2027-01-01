import {createServer} from 'node:http';
import {runLeasedReport} from '../src/stage-performance-report/runLeasedReport.mjs';

const PROJECT='https://okuravitxocyevkexfgi.supabase.co';
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const MAX_BODY=2048;

// The bridge is never included in the frontend build. It accepts only player JWTs
// from this particular localhost game and only exposes the equivalent click endpoint.
export function createLocalStageReportServer({gamePort,verifyUser,rpc,run=runLeasedReport}){
 const origins=new Set(['http://127.0.0.1:'+gamePort,'http://localhost:'+gamePort]);
 let running=false;
 const server=createServer(async(req,res)=>{
  const origin=req.headers.origin;
  const reply=(status,body)=>{res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store',...origins.has(origin)?{'Access-Control-Allow-Origin':origin,'Vary':'Origin'}:{}});res.end(JSON.stringify(body));};
  if(!origins.has(origin)||req.url!=='/stage-report-click')return reply(403,{status:'unauthorized'});
  if(req.method==='OPTIONS'){
   res.writeHead(204,{'Access-Control-Allow-Origin':origin,'Vary':'Origin','Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'authorization, content-type','Cache-Control':'no-store'});return res.end();
  }
  if(req.method!=='POST')return reply(405,{status:'method_not_allowed'});
  const token=req.headers.authorization?.match(/^Bearer (\S+)$/i)?.[1];
  if(!token||token.length>8192)return reply(401,{status:'unauthorized'});
  if(running)return reply(200,{status:'busy'});
  running=true;
  try{
   let raw='';for await(const chunk of req){raw+=chunk;if(Buffer.byteLength(raw)>MAX_BODY)return reply(413,{status:'invalid_request'});}
   let body;try{body=JSON.parse(raw);}catch{return reply(400,{status:'invalid_request'});}
   if(!uuid(body?.stageId)||!uuid(body?.teamId))return reply(400,{status:'invalid_request'});
   const user=await verifyUser(token);
   if(!user||!uuid(user.id)||user.is_anonymous)return reply(401,{status:'unauthorized'});
   const result=await run(rpc,{stageId:body.stageId,teamId:body.teamId,userId:user.id});
   return reply(200,{status:result.status});
  }catch{return reply(503,{status:'worker_unavailable'});}
  finally{running=false;}
 });
 server.requestTimeout=15000;
 server.headersTimeout=5000;
 return server;
}

export async function runLightweightReport(rpc,scope){
 return rpc('generate_lightweight_stage_report_v1',{p_stage_id:scope.stageId,p_team_id:scope.teamId,p_user_id:scope.userId});
}

export async function startLocalStageReportWorker(gamePort){
 const service=process.env.PPM_STAGE_REPORT_SERVICE_ROLE_KEY?.trim();
 // Accept only this project's legacy service_role JWT, never a browser key.
 let claims;try{claims=JSON.parse(Buffer.from(service?.split('.')[1]||'','base64url').toString('utf8'));}catch{}
 if(!service||claims?.role!=='service_role'||claims?.ref!=='okuravitxocyevkexfgi')throw Error('Local stage report testing requires the PPM legacy service_role key in PPM_STAGE_REPORT_SERVICE_ROLE_KEY (server-only).');
 const configured=process.env.VITE_SUPABASE_URL?.trim().replace(/\/$/,'');
 if(configured&&configured!==PROJECT)throw Error('Local stage report pilot requires the authorized PPM project.');
 const {createClient}=await import('@supabase/supabase-js');
 const client=createClient(PROJECT,service,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
 const verifyUser=async token=>{const {data,error}=await client.auth.getUser(token);return error?null:data?.user;};
 const rpc=async(name,args)=>{const {data,error}=await client.rpc(name,args);if(error)throw Error('worker_rpc_failed');return data;};
 // Explicit localhost opt-in; no fallback to the heavy path if the pilot RPC is missing.
 const lightweight=process.env.PPM_STAGE_REPORT_LIGHTWEIGHT==='1';
 const run=lightweight?runLightweightReport:runLeasedReport;
 const server=createLocalStageReportServer({gamePort,verifyUser,rpc,run});
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(8765,'127.0.0.1',resolve);});
 console.log(lightweight?'Local lightweight stage report processor ready on loopback (port 8765). Requires the guarded LECO pilot RPC. No hosted deployment.':'Local stage report processor ready on loopback (port 8765). No hosted deployment.');
 return server;
}
