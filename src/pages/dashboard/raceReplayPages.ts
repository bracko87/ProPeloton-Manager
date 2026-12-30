type RpcResult = { data: any; error: any };
type ReadRpc = (name: string, args: Record<string, unknown>) => PromiseLike<RpcResult>;
const single = (value: any) => Array.isArray(value) ? value[0] : value;
const missing = (e: any) => e?.code === 'PGRST202' || e?.code === '42883';
const failure = (message: string): RpcResult => ({data:null,error:{message}});
const PAYLOAD='get_authorized_race_stage_replay_payload_v1';

export async function readRaceReplayStatus(rpc: ReadRpc, stageId: string): Promise<RpcResult> {
  const args={p_stage_id:stageId};
  const result=await rpc('get_authorized_race_stage_replay_status_v1',args);
  return missing(result.error) ? await rpc(PAYLOAD,args) : result;
}

// Cache only one immutable replay per mounted viewer, never authorization or
// lifecycle state. Each call checks fresh access and the exact simulation run.
export function createRaceReplayLoader(rpc: ReadRpc) {
  let cache: {stage:string;run:string;count:number;frames:unknown[]}|null=null;
  let flight: {stage:string;run:string;count:number;promise:Promise<unknown[]>}|null=null;
  return async (stageId: string,cancelled:()=>boolean=()=>false):Promise<RpcResult> => {
    try {
      if(cancelled()) return failure('Replay request cancelled');
      const args={p_stage_id:stageId};
      const meta=await rpc('get_authorized_race_stage_paged_replay_metadata_v1',args);
      if(cancelled())return failure('Replay request cancelled');
      if(missing(meta.error)){cache=null;return await rpc(PAYLOAD,args);}
      if(meta.error)return meta;
      const m=single(meta.data);
      if(m?.status==='legacy_payload_required'){cache=null;return await rpc(PAYLOAD,args);}
      if(m?.status!=='available'||m.access_required!==false){cache=null;return meta;}
      const run=m.simulation_run_id,count=m.replay_frame_count;
      if(m.replay_storage!=='paged_v1'||m.stage_id!==stageId||typeof run!=='string'||
         !Number.isInteger(count)||count<2||count>1000||
         !Array.isArray(m.output_snapshot?.universalResult?.replayTimeline?.checkpoints)||
         m.output_snapshot.universalResult.replayTimeline.checkpoints.length!==0)return failure('Invalid replay page metadata');
      let frames:unknown[];
      if(cache&&cache.stage===stageId&&cache.run===run&&cache.count===count)frames=cache.frames;
      else {
        const previous=flight;
        if(!previous||previous.stage!==stageId||previous.run!==run||previous.count!==count){
          const promise=(async()=>{
            const all:unknown[]=[];
            let cursor=0;
            while(cursor<count){
              if(cancelled())throw Error('Replay request cancelled');
              const response=await rpc('get_authorized_race_stage_replay_page_v1',{...args,p_simulation_run_id:run,p_start:cursor});
              if(response.error)throw Error(response.error.message||'Replay page request failed');
              const p=single(response.data);
              if(p?.status!=='page'||p.start!==cursor||p.frame_count!==count||!Number.isInteger(p.next)||
                p.next<=cursor||p.next>count||p.next-cursor>8||!Array.isArray(p.frames)||p.frames.length!==p.next-cursor||
                p.frames.some((f:any,i:number)=>f?.checkpointIndex!==cursor+i))
                throw Error('Replay page integrity check failed');
              all.push(...p.frames);cursor=p.next;
            }
            if(cancelled())throw Error('Replay request cancelled');
            return all;
          })();
          flight={stage:stageId,run,count,promise};
        }
        const current=flight!;
        try {frames=await current.promise;} finally {if(flight===current)flight=null;}
        if(cancelled())return failure('Replay request cancelled');
        cache={stage:stageId,run,count,frames};
      }
      if(cancelled())return failure('Replay request cancelled');
      return {data:{...m,output_snapshot:{...m.output_snapshot,universalResult:{...m.output_snapshot.universalResult,replayTimeline:{...m.output_snapshot.universalResult.replayTimeline,checkpoints:frames}}}},error:null};
    } catch (e) {return failure(e instanceof Error?e.message:'Replay page request failed');}
  };
}
