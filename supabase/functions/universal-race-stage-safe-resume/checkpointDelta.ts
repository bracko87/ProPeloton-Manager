type Checkpoint=Record<string,unknown>;
export type CheckpointDelta={version:1;set:Checkpoint;remove:string[]};
// Checkpoints are JSON objects. Compare serialized values, not object identity:
// a worker may mutate nested values before saving.
export function buildCheckpointDelta(previous:Checkpoint,next:Checkpoint):CheckpointDelta{
 const set:Checkpoint=Object.create(null);
 const remove:string[]=[];
 for(const key of Object.keys(previous)){
   if(!Object.hasOwn(next,key)||next[key]===undefined)remove.push(key);
 }
 for(const key of Object.keys(next)){
   if(next[key]===undefined)continue;
   if(!Object.hasOwn(previous,key)||JSON.stringify(previous[key])!==JSON.stringify(next[key]))set[key]=next[key];
 }
 return {version:1,set,remove};
}
export function applyCheckpointDelta(previous:Checkpoint,delta:CheckpointDelta):Checkpoint{
 if(delta.version!==1)throw new Error('Unsupported checkpoint delta');
 const result:Checkpoint=Object.assign(Object.create(null),previous);
 for(const key of delta.remove)delete result[key];
 for(const key of Object.keys(delta.set))result[key]=delta.set[key];
 return result;
}
