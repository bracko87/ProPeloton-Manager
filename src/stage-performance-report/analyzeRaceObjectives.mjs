const finite=n=>typeof n==='number'&&Number.isFinite(n);
export function analyzeRaceObjectives(evidence){
 const events=Array.isArray(evidence?.events)?evidence.events:[];
 const commands=Array.isArray(evidence?.commands)?evidence.commands:[];
 return commands.flatMap(r=>(Array.isArray(r.phases)?r.phases:[]).map(p=>{
 const e=events.find(x=>x.riderId===r.riderId&&x.phaseNumber===p.phaseNumber);
 const observations=[];
 for(const key of ['openingBreakaway','breakawayAtEnd','successfulAttack']){
 if(typeof e?.[key]==='boolean') observations.push({code:key,value:e[key]});
 }
 for(const key of ['performanceModifier','roleAdjustedEffortMultiplier']){
 if(finite(p.effect?.[key])) observations.push({code:key,value:p.effect[key]});
 }
 return {riderId:r.riderId,phaseNumber:p.phaseNumber,command:p.resolvedCommand??null,observations};
 }));
}
