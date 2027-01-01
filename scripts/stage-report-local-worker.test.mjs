import test from 'node:test';
import assert from 'node:assert/strict';
import {createLocalStageReportServer} from './stage-report-local-worker.mjs';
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
