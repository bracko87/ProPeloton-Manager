// Optional hook for the trusted worker after its ordinary successful completion.
// Leave disabled until the single shared stabilized worker is approved.
import {captureCompactAfterSubmit} from './captureCompactAfterSubmit.mjs';
export async function captureWorkerStageReport(supabase,stageId,runId,output,receipt,readFlag=()=>globalThis.Deno?.env?.get('PPM_STAGE_REPORT_AUTO_COMPACT')){
 try{
  return await captureCompactAfterSubmit({enabled:readFlag()==='1',stageId,runId,output,receipt,
   send:async args=>{
    const {data,error}=await supabase.rpc('capture_stage_report_sections_v1',args).abortSignal(AbortSignal.timeout(600));
    return !error&&data===true;
   }});
 }catch{return 'skipped';}
}
