// Private experiment: registered climbs are intended design, not verified survey data.
export function reconcileMountain(stage, climbs) {
 if(stage.stageFormat!=='road_race'||stage.terrainType!=='mountain')return {stage,changes:[]}
 const original=stage.profilePoints.map(p=>({...p})).sort((a,b)=>a.km-b.km)
 if(original.length<2||original[0].km!==0||original.at(-1).km!==stage.distanceKm)throw Error('Incomplete profile')
 const elevation=k=>{
 const i=original.findIndex(p=>p.km>=k)
 if(i<0)throw Error('Missing endpoint')
 if(i===0||original[i].km===k)return original[i].elevationM
 const a=original[i-1],b=original[i]
 return a.elevationM+(b.elevationM-a.elevationM)*(k-a.km)/(b.km-a.km)
 }
 const segments=(climbs??[]).map(c=>({end:Number(c.km),length:Number(c.length_km),gradient:Number(c.avg_gradient)})).map(c=>({...c,start:c.end-c.length})).sort((a,b)=>a.start-b.start)
 for(let i=0;i<segments.length;i++){
 const c=segments[i]
 if(![c.start,c.end,c.length,c.gradient].every(Number.isFinite)||c.start<0||c.end>stage.distanceKm||c.length<=0||c.gradient<=0||(i&&c.start<segments[i-1].end))throw Error('Invalid or overlapping registered climb')
 }
 const changes=segments.map(c=>({...c,actualGain:elevation(c.end)-elevation(c.start),targetGain:c.length*c.gradient*10})).filter(c=>c.targetGain-c.actualGain>c.length*10)
 const knots=[...new Set([...original.map(p=>p.km),...changes.flatMap(c=>[c.start,c.end])])].sort((a,b)=>a-b)
 const points=knots.map(k=>({km:k,elevationM:elevation(k)+changes.reduce((sum,c)=>sum+(c.targetGain-c.actualGain)*Math.max(0,Math.min(1,(k-c.start)/c.length)),0)}))
 const sampledGain=points.slice(1).reduce((sum,p,i)=>sum+Math.max(0,p.elevationM-points[i].elevationM),0)
 const summit=segments.some(c=>Math.abs(c.end-stage.distanceKm)<=0.25&&c.length>=6&&c.gradient>=5)
 const warnings=[]
 if(sampledGain>stage.elevationGainM+0.000001){
 // Reject the proposed reconstruction, not the race. Keep original physical data.
 // The existing profile can itself exceed the declared budget; report that separately.
 const originalGain=original.slice(1).reduce((sum,p,i)=>sum+Math.max(0,p.elevationM-original[i].elevationM),0)
 warnings.push('reconstruction_rejected_ascent_budget')
 if(originalGain>stage.elevationGainM)warnings.push('original_ascent_exceeds_declared')
 return {stage,changes:[],rejectedChanges:changes,sampledGain:originalGain,proposedGain:sampledGain,warnings,summitCandidate:summit}
 }
 if(stage.summitFinish!==summit)warnings.push('summit_metadata_disagreement')
 // Do not silently change finish type or summit flag; review conflicts separately.
 return {stage:{...stage,profilePoints:points},changes,sampledGain,warnings,summitCandidate:summit}
}

 // Apply only at initial calculation, never during checkpoint resume.
 export function prepareVersionIMountainInput(input, climbs) {
   const stage=input.stage
   if(stage.stageFormat!=='road_race'||stage.terrainType!=='mountain')return {input,audit:null}
   if(!Array.isArray(climbs)||!climbs.length)return {input,audit:{warnings:['registered_climbs_missing']}}
   const result=reconcileMountain(stage,climbs)
   const next={...result.stage,summitFinish:result.summitCandidate,summitFinishSelectivityV1:result.summitCandidate}
   if(stage.summitFinish&&!result.summitCandidate){
     const p=next.profilePoints
     next.finishType=p.at(-1).elevationM<p.at(-2).elevationM?'flat_finish':'uphill_finish'
   }
   if(result.summitCandidate)next.finishType='summit_finish'
   return {input:{...input,stage:next},audit:{changes:result.changes,rejectedChanges:result.rejectedChanges??[],warnings:result.warnings,sampledGain:result.sampledGain,proposedGain:result.proposedGain??null}}
 }
