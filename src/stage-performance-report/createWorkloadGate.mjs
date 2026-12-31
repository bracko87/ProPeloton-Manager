// Internal worker only. Fail closed if workload cannot be established.
export function createWorkloadGate(query){
 return async function canRun(){
 try{
 const {rows}=await query("select not exists (select 1 from public.race_stage_simulation_runs where status not in ('completed','failed','cancelled') or status is null) as allowed",[]);
 return rows.length===1&&rows[0].allowed===true;
 }catch{return false;}
 };
}
