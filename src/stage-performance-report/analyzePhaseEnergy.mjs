const finite = n => typeof n === 'number' && Number.isFinite(n);
export function analyzePhaseEnergy(evidence) {
 return (Array.isArray(evidence?.phaseEnergy)?evidence.phaseEnergy:[]).map(p=>{
 const observations=[];
 if(finite(p.startEnergy)&&finite(p.energyAfterPhase)) observations.push({code:'phase_energy_change',value:p.startEnergy-p.energyAfterPhase});
 if(finite(p.objectiveEnergyCost)) observations.push({code:'objective_energy_cost',value:p.objectiveEnergyCost});
 if(finite(p.baselinePhaseEnergyCost)&&finite(p.totalPhaseEnergyCost)) observations.push({code:'cost_above_baseline',value:p.totalPhaseEnergyCost-p.baselinePhaseEnergyCost});
 if(finite(p.supportWorkScore)) observations.push({code:'support_work_recorded',value:p.supportWorkScore});
 if(finite(p.protectionReceivedScore)) observations.push({code:'protection_received_recorded',value:p.protectionReceivedScore});
 return {riderId:p.riderId,phaseNumber:p.phaseNumber,command:p.command??null,observations};
 });
}
