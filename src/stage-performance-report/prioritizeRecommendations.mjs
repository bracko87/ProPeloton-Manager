const priorities={review_resource_shortages:1,review_nutrition_penalty:1,review_recovery_before_next_race:2,review_failed_attack_timing:3,review_effort_if_conserving_energy:4};
export function prioritizeRecommendations(recommendations){
 const groups=new Map();
 for(const r of Array.isArray(recommendations)?recommendations:[]){
 if(!Object.hasOwn(priorities,r.code)) continue;
 const key=JSON.stringify([r.code,r.riderId??null]);
 if(!groups.has(key)) groups.set(key,{code:r.code,riderId:r.riderId??null,priority:priorities[r.code],evidence:[]});
 const g=groups.get(key);
 const item={phaseNumber:r.phaseNumber??null,details:r.evidence??{}};
 if(!g.evidence.some(e=>JSON.stringify(e)===JSON.stringify(item)))g.evidence.push(item);
 }
 return [...groups.values()].sort((a,b)=>a.priority-b.priority||a.code.localeCompare(b.code,'en')||String(a.riderId??'').localeCompare(String(b.riderId??''),'en'));
}
