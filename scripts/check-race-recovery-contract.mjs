import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const worker=readFileSync(new URL('../supabase/functions/universal-race-stage-safe-resume/index.ts',import.meta.url),'utf8');
for(const marker of ['step8Substage','substage==="incidents"','substage==="riders"','substage==="teams"','delete next.step8Substage','step===8&&next.step8Substage!==undefined?8','function* serializedPieces','for(const piece of serializedPieces(next))','universal_race_stage_write_checkpoint_chunk_v1','universal_race_stage_finalize_checkpoint_chunks_v1','universal_race_stage_claim_safe_step_v2']) assert.ok(worker.includes(marker),'Missing recovery contract: '+marker);
assert.ok(!worker.includes('universal_race_stage_claim_coastline_local_v1'),'Emergency local worker must never be deployed');
console.log('Race recovery source contract passed (static guard only).');

// Guard resumable replay batches and cross-batch commentary continuity.
for(const marker of ['checkpoint.step8FrameCursor??0','Math.min(frames.length,cursor+16)','frames.slice(cursor,batchEnd)','cursor>0?frames[cursor-1]:null','delete next.step8FrameCursor']) assert.ok(worker.includes(marker),'Missing replay batch contract: '+marker);
assert.equal(worker.split('frames.slice(cursor,batchEnd)').length-1,2);
console.log('Replay batch source contract passed (static guard only).');
