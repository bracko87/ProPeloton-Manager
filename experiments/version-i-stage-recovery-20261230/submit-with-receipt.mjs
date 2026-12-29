// The same lease is used for lookup; never re-upload on a transport ambiguity.
export async function submitWithReceipt(rpc,args) {
  try {
    return await rpc('universal_race_stage_submit_chunked_with_receipt_v1',args);
  } catch (error) {
    if (!/\b(500|502|503|504|520|522|524)\b|failed to fetch|timeout|connection/i.test(String(error?.message??error))) throw error;
    const {p_stage_id,p_simulation_run_id,p_lease_token}=args;
    let receipt;
    try {receipt=await rpc('universal_race_stage_read_submission_receipt_v1',{p_stage_id,p_simulation_run_id,p_lease_token});}
    catch {throw error;}
    if (receipt?.status==='calculated_hidden'&&receipt.stage_id===p_stage_id&&
        receipt.simulation_run_id===p_simulation_run_id&&receipt.phase11_manifest_ready===true&&
        receipt.results_published===false&&receipt.official_outputs_persisted===false&&
        /^[a-f0-9]{32}$/.test(receipt.input_hash_md5??'')&&/^[a-f0-9]{32}$/.test(receipt.output_hash_md5??'')) return receipt;
    throw error;
  }
}
