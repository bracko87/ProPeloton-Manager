// Internal validation; database caller must load authoritative rows.
export function validateOfficialRun({run,results,stageId,raceId,publication}){
 if(!run?.id||!stageId||!raceId||run.stage_id!==stageId||run.race_id!==raceId||run.status!=='completed') throw new Error('official_run_required');
 const s=run.result_summary_json;
 if(s?.verification_only!==false) throw new Error('published_run_required');
 if(publication!==undefined){
 if(publication?.stage_id!==stageId||publication.calculation_run_id!==run.id||publication.calculation_status!=='done'||publication.completion_status!=='done'||publication.results_published!==true||!publication.results_published_at_real) throw new Error('published_run_required');
 }else if(s.results_published!==true||s.official_outputs_persisted!==true) throw new Error('published_run_required');
 if(!Array.isArray(results)||!results.length||results.some(r=>r.simulation_run_id!==run.id||r.stage_id!==stageId||r.race_id!==raceId)) throw new Error('result_run_mismatch');
 return true;
}
