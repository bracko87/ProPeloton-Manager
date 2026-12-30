// Create per bounded worker batch, never in a public request handler.
// Only immutable official run evidence may be loaded; authorization/publication
// checks remain mandatory for every report, including cache hits.
export function createStageEvidenceCache({load,maxBytes=32*1024*1024}){
 if(typeof load!=='function'||!Number.isSafeInteger(maxBytes)||maxBytes<1)throw new Error('invalid_cache_config');
 let entry=null;
 let pending=null;
 let epoch=0;
 return {
 async get(key){
 const {raceId,stageId,simulationRunId}=key;
 if(![raceId,stageId,simulationRunId].every(v=>typeof v==='string'&&v))throw new Error('invalid_run_key');
 const identity=JSON.stringify([raceId,stageId,simulationRunId]);
 if(entry?.identity===identity)return entry.value;
 if(pending?.identity===identity)return pending.promise;
 if(pending)throw new Error('concurrent_stage_load');
 entry=null;
 const generation=epoch;
 const promise=Promise.resolve().then(()=>load({raceId,stageId,simulationRunId})).then(value=>{
 if(value?.id!==simulationRunId||value.race_id!==raceId||value.stage_id!==stageId||value.status!=='completed')throw new Error('run_mismatch');
 const bytes=Buffer.byteLength(JSON.stringify(value),'utf8');
 if(bytes<=maxBytes&&generation===epoch)entry={identity,value};
 return value;
 });
 pending={identity,promise};
 try{return await promise;}finally{if(pending?.promise===promise)pending=null;}
 },
 clear(){epoch++;entry=null;}
 };
}
