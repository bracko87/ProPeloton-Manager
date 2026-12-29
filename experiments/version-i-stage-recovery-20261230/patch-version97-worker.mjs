// Run on a private copy of the exact deployed worker entrypoint, not main.
// The deployment bundle imports must remain pinned. No automatic deployment.
import fs from 'node:fs';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
const path=process.argv[2]; if(!path) throw Error('Usage: node patch-version97-worker.mjs <index.ts>');
let source=fs.readFileSync(path,'utf8');
assert.equal(createHash('sha256').update(source).digest('hex'),'67d8753ba8aab501269351d3251dda891470a211f30df5632257effd23989357','Not the verified deployed v97 source');
const replace=(before,after)=>{assert.equal(source.split(before).length,2,'Unexpected worker source: '+before.slice(0,100));source=source.replace(before,after);};
replace('    const replaySynchronization=selectedCore.buildUniversalReplaySynchronizationSummary(', `    if(useI){
      const repaired=reconcileBridgeIncidentCommentary(replayTimeline,(checkpoint.phase10Incidents as any)?.incidents);
      if(repaired)console.info(JSON.stringify({event:"version_i_bridge_incident_commentary_reconciled",stageId,step,repaired}));
    }
    const replaySynchronization=selectedCore.buildUniversalReplaySynchronizationSummary(`);
replace('      throw new Error("Pilot replay synchronization failed: refusing degraded official publication.");', `      throw new Error("Pilot replay synchronization failed: refusing degraded official publication. "+
        JSON.stringify({replayIssueTypes:[...new Set(result.replaySynchronization.issues.map(x=>x.split(":")[0]))],
          acceptanceIssues:result.phase78Acceptance.issues, replayIssueCount:result.replaySynchronization.issues.length}));`);
if(process.argv.includes('--receipt')){
  replace('    const submit=await rpc<JsonObject>(supabase,"universal_race_stage_submit_chunked_calculation_v1",{','    const submit=await submitWithReceipt((name: string,args: JsonObject)=>rpc<JsonObject>(supabase,name,args),{');
  source='import { submitWithReceipt } from "./submit-with-receipt.mjs";\n'+source;
}
source='import { reconcileBridgeIncidentCommentary } from "./reconcile-bridge-incident-commentary.mjs";\n'+source;
fs.writeFileSync(path,source);
console.log('Patched worker SHA256',createHash('sha256').update(source).digest('hex'));
