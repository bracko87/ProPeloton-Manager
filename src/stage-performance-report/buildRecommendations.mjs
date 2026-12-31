const finite=n=>typeof n==='number'&&Number.isFinite(n);
export function buildRecommendations(evidence){
 const out=[];
 const rows=v=>Array.isArray(v)?v:[];
 for(const p of rows(evidence?.phaseEnergy)){
 if(finite(p.totalPhaseEnergyCost)&&finite(p.baselinePhaseEnergyCost)&&p.totalPhaseEnergyCost>p.baselinePhaseEnergyCost)
 out.push({code:'review_effort_if_conserving_energy',riderId:p.riderId,phaseNumber:p.phaseNumber,evidence:{extraCost:p.totalPhaseEnergyCost-p.baselinePhaseEnergyCost}});
 }
 for(const r of rows(evidence?.recovery)){
 if(finite(r.estimatedDaysToFullRecovery)&&r.estimatedDaysToFullRecovery>0)
 out.push({code:'review_recovery_before_next_race',riderId:r.riderId,evidence:{estimatedDays:r.estimatedDaysToFullRecovery}});
 }
 for(const r of rows(evidence?.resources)){
 if(finite(r.shortagePenaltyPoints)&&r.shortagePenaltyPoints>0)
 out.push({code:'review_resource_shortages',evidence:{shortagePenaltyPoints:r.shortagePenaltyPoints}});
 }
 for(const r of rows(evidence?.resources)){
 for(const key of ['supplyEnergyPenaltyPct','supplyFatiguePenaltyPct']){
 if(finite(r[key])&&r[key]>0) out.push({code:'review_nutrition_penalty',evidence:{metric:key,value:r[key]}});
 }
 }
 for(const a of rows(evidence?.attackAttempts)){
 if(a.attackSucceeded===false&&finite(a.attackEnergyCost)&&a.attackEnergyCost>0)
 out.push({code:'review_failed_attack_timing',riderId:a.riderId,phaseNumber:a.phaseNumber,evidence:{energyCost:a.attackEnergyCost}});
 }
 return out;
}
