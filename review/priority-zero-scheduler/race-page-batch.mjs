// Review-only adapter contract for a sequential replay transform.
// No sporting physics, live RPC or production database changes.
// Storage must enforce the same run/revision and fenced cursor CAS transaction.
export async function processReplayPage({identity, cursor, total, limit=8, maxBytes=2*1024*1024, readSource, readPrevious, transform, commit}) {
  if (!identity || !['stageId','runId','revision','token'].every(k=>typeof identity[k]==='string'&&identity[k].length>0)
      || !Number.isSafeInteger(identity.epoch) || identity.epoch<1
      || !Number.isSafeInteger(cursor)||!Number.isSafeInteger(total)||cursor<0||total<1||cursor>total
      || !Number.isSafeInteger(limit)||limit<1||limit>8||!Number.isSafeInteger(maxBytes)||maxBytes<1)
    throw Error('Invalid bounded replay claim');
  if(cursor===total)return {status:'already_complete',cursor};
  // Reader must enforce the byte cap BEFORE transmitting the response.
  const page=await readSource(identity,cursor,Math.min(limit,total-cursor),maxBytes);
  if(!page||page.start!==cursor||page.runId!==identity.runId||page.revision!==identity.revision||
     !Array.isArray(page.frames)||page.frames.length<1||page.frames.length>Math.min(limit,total-cursor))
    throw Error('Invalid immutable replay source page');
  const bytes=v=>new TextEncoder().encode(JSON.stringify(v)).length;
  if(bytes(page.frames)>maxBytes)throw Error('Replay page exceeds byte cap');
  let previous=null;
  if(cursor>0){
    const row=await readPrevious(identity,cursor-1,maxBytes);
    if(!row||row.index!==cursor-1||row.runId!==identity.runId||row.revision!==identity.revision||
       row.frame==null||bytes(row.frame)>maxBytes)throw Error('Missing transformed predecessor');
    previous=row.frame;
  }
  const output=[];
  for(const frame of page.frames) {
    // Transformer owns any clone needed and must be deterministic.
    const result=await transform(frame,previous);
    if(result==null)throw Error('Invalid replay transform');
    output.push(result);previous=result;
    if(bytes(output)>maxBytes)throw Error('Transformed page exceeds byte cap');
  }
  const next=cursor+output.length;
  // Must atomically validate lease, write immutable page, update cursor AND release gate.
  // Never publish anything here. Final publication requires independent parity checks.
  const receipt=await commit(identity,{start:cursor,next,frames:output,total});
  if(receipt?.status!=='committed'||receipt.cursor!==next)throw Error('Fenced replay page commit rejected');
  return {status:next===total?'complete':'yielded',cursor:next};
}
