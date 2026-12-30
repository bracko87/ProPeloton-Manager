import assert from 'node:assert/strict';
import {createRaceReplayLoader,readRaceReplayStatus} from '../src/pages/dashboard/raceReplayPages.ts';
const stage='stage-a',run='run-a',frames=Array.from({length:300},(_,checkpointIndex)=>({checkpointIndex,detail:'frame'+checkpointIndex}));
const meta={stage_id:stage,simulation_run_id:run,status:'available',access_required:false,replay_storage:'paged_v1',replay_frame_count:frames.length,input_snapshot:{example:1},output_snapshot:{universalResult:{replayTimeline:{checkpoints:[]}}}};
let pages=0,legacy=0,status=0,metas=0,active=0,maxActive=0,mode='normal',cancel=false;
const rpc=async(name,args)=>{
 if(name.includes('status_v1')){status++;return {data:{status:'available'},error:null};}
 if(name.includes('payload_v1')){legacy++;return {data:'legacy',error:null};}
 if(name.includes('metadata_v1')){metas++;return mode==='missing'?{error:{code:'PGRST202'}}:mode==='denied'?{data:{status:'available',access_required:true}}:mode==='legacy'?{data:{status:'legacy_payload_required'}}:mode==='timeout'?{error:{code:'57014'}}:{data:meta,error:null};}
 pages++;active++;maxActive=Math.max(maxActive,active);
 await new Promise(resolve=>setImmediate(resolve));active--;
 const start=args.p_start,next=Math.min(start+8,frames.length);
 if(mode==='cancel')cancel=true;
 return {data:{status:'page',start,next,frame_count:frames.length,frames:mode==='corrupt'?[{checkpointIndex:99},...frames.slice(start+1,next)]:frames.slice(start,next)},error:null};
};
assert.equal((await readRaceReplayStatus(rpc,stage)).data.status,'available');assert.equal(status,1);assert.equal(pages,0);assert.equal(legacy,0);
const load=createRaceReplayLoader(rpc);
const [a,b]=await Promise.all([load(stage),load(stage)]);assert.equal(a.error,null);assert.deepEqual(a.data.output_snapshot.universalResult.replayTimeline.checkpoints,frames);assert.deepEqual(b,a);assert.equal(pages,38);assert.equal(maxActive,1);
await load(stage);assert.equal(pages,38);assert.equal(metas,3);
mode='denied';assert.equal((await load(stage)).data.access_required,true);assert.equal(pages,38);
mode='timeout';assert.equal((await load(stage)).error.code,'57014');assert.equal(legacy,0);
mode='legacy';assert.equal((await load(stage)).data,'legacy');assert.equal(legacy,1);
mode='missing';assert.equal((await load(stage)).data,'legacy');assert.equal(legacy,2);
mode='corrupt';assert.match((await load(stage)).error.message,/integrity/);
mode='cancel';assert.match((await load(stage,()=>cancel)).error.message,/cancelled/);
console.log('PASS 300 frames, one concurrent page request, coalesced initial/refresh, cache access re-check, denied, no timeout fallback, legacy compatibility, corrupt page and cancellation');
