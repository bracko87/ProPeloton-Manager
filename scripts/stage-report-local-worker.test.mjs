import test from 'node:test';
import assert from 'node:assert/strict';
import {createLocalStageReportServer,runLightweightReport} from './stage-report-local-worker.mjs';
test('local click bridge validates origin, session, scope and never echoes secrets/evidence',async()=>{
 const stage='00000000-0000-4000-8000-000000000001',team='00000000-0000-4000-8000-000000000002',user='00000000-0000-4000-8000-000000000003';
 let runs=0;
 const server=createLocalStageReportServer({gamePort:8000,verifyUser:async token=>token==='valid'?{id:user,is_anonymous:false}:null,rpc:()=>{},run:async(_,scope)=>{runs++;assert.deepEqual(scope,{stageId:stage,teamId:team,userId:user});return {status:'completed',private:'not returned'};}});
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
 const url='http://127.0.0.1:'+server.address().port+'/stage-report-click';
 const send=(origin,token,body={stageId:stage,teamId:team})=>fetch(url,{method:'POST',headers:{origin,authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify(body)});
 assert.equal((await send('https://outside.example','valid')).status,403);
 assert.equal((await send('http://localhost:8000','bad')).status,401);
 assert.equal((await send('http://localhost:8000','valid',{stageId:'invalid',teamId:team})).status,400);
 const pre=await fetch(url,{method:'OPTIONS',headers:{origin:'http://localhost:8000'}});assert.equal(pre.status,204);
 const ok=await send('http://localhost:8000','valid');assert.equal(ok.status,200);assert.deepEqual(await ok.json(),{status:'completed'});assert.equal(runs,1);
 }finally{await new Promise(r=>server.close(r));}
});

test('one active computation even with 1, 5, 10 and 25 simultaneous player requests',async()=>{
 const stage='00000000-0000-4000-8000-000000000001',team='00000000-0000-4000-8000-000000000002',user='00000000-0000-4000-8000-000000000003';
 for(const count of [1,5,10,25]){
  let release,entered,active=0,peak=0,total=0;
  const enteredSignal=new Promise(r=>entered=r);
  const hold=new Promise(r=>release=r);
  const server=createLocalStageReportServer({gamePort:8000,verifyUser:async()=>({id:user,is_anonymous:false}),rpc:()=>{},run:async()=>{total++;active++;peak=Math.max(peak,active);entered();await hold;active--;return {status:'completed'};}});
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  try{
   const url='http://127.0.0.1:'+server.address().port+'/stage-report-click';
   const send=()=>fetch(url,{method:'POST',headers:{origin:'http://localhost:8000',authorization:'Bearer valid','content-type':'application/json'},body:JSON.stringify({stageId:stage,teamId:team})}).then(r=>r.json());
   const first=send();
   await enteredSignal;
   const others=await Promise.all(Array.from({length:count-1},send));
   assert.ok(others.every(x=>x.status==='busy'));
   assert.equal(peak,1);assert.equal(total,1);
   release();assert.equal((await first).status,'completed');
  }finally{release();await new Promise(r=>server.close(r));}
 }
});

test('lightweight pilot uses only the atomic scoped RPC and never falls back to snapshot generation',async()=>{
 const scope={stageId:'00000000-0000-4000-8000-000000000001',teamId:'efaafbba-f8a7-482f-8e8e-0a4b48d4f0a7',userId:'00000000-0000-4000-8000-000000000003'};
 let calls=0;
 assert.deepEqual(await runLightweightReport(async(name,args)=>{calls++;assert.equal(name,'generate_lightweight_stage_report_v1');assert.deepEqual(args,{p_stage_id:scope.stageId,p_team_id:scope.teamId,p_user_id:scope.userId});return {status:'completed'};},scope),{status:'completed'});
 assert.equal(calls,1);
 await assert.rejects(runLightweightReport(async()=>{calls++;throw Error('missing RPC');},scope));assert.equal(calls,2);
});
