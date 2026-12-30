import {strict as assert} from 'node:assert';
import {test} from 'node:test';
import {processReplayPage} from './race-page-batch.mjs';
test('250 frames, 167 riders, bounded page transform matches sequential reference byte-for-byte, restart retry',async()=>{
 const source=Array.from({length:250},(_,i)=>({i,riders:Array.from({length:167},(_,r)=>({id:r,group:(i+r)%7,points:(i*r)%31}))}));
 const transform=(f,prev)=>({...f,changes:prev?f.riders.filter((x,i)=>x.group!==prev.riders[i].group).map(x=>x.id):[]});
 const expected=[];for(const f of source)expected.push(transform(f,expected.at(-1)));
 let state={cursor:0,frames:[],epoch:1};const identity={stageId:'fixture',runId:'run',revision:'fixed',token:'token',epoch:1};
 let maxRead=0,crash=true;
 const make=()=>({
  identity,cursor:state.cursor,total:source.length,
  readSource:async(id,start,limit)=>{maxRead=Math.max(maxRead,limit);return {start,runId:id.runId,revision:id.revision,frames:structuredClone(source.slice(start,start+limit))}},
  readPrevious:async(id,index)=>({index,runId:id.runId,revision:id.revision,frame:structuredClone(state.frames[index])}),
  transform,
  commit:async(id,p)=>{if(crash&&p.start===16){crash=false;throw Error('simulated restart before atomic commit')};if(id.epoch!==state.epoch||p.start!==state.cursor)return {status:'rejected'};state.frames.push(...structuredClone(p.frames));state.cursor=p.next;return {status:'committed',cursor:p.next}}
 });
 for(let i=0;i<2;i++)await processReplayPage(make());
 await assert.rejects(processReplayPage(make()),/simulated restart/);assert.equal(state.cursor,16);
 state=structuredClone(state);
 while(state.cursor<source.length)await processReplayPage(make());
 assert.equal(JSON.stringify(state.frames),JSON.stringify(expected));assert.equal(maxRead,8);
});
test('rejects source revision mismatch, oversized page, stale commit and missing predecessor',async()=>{
 const identity={stageId:'s',runId:'r',revision:'v',token:'t',epoch:1};
 const o={identity,cursor:0,total:2,readSource:async()=>({start:0,runId:'r',revision:'v',frames:[{x:1}]}),readPrevious:async()=>null,transform:x=>x,commit:async()=>({status:'rejected'})};
 await assert.rejects(processReplayPage({...o,readSource:async()=>({start:0,runId:'r',revision:'wrong',frames:[{}]})}),/immutable/);
 await assert.rejects(processReplayPage({...o,maxBytes:1}),/byte cap/);
 await assert.rejects(processReplayPage(o),/rejected/);
 await assert.rejects(processReplayPage({...o,cursor:1,readSource:async()=>({start:1,runId:'r',revision:'v',frames:[{}]})}),/predecessor/);
});
