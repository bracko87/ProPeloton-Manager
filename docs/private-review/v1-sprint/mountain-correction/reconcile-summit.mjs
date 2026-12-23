// Offline experiment only. Registered climb is treated as intended design.
export function reconcileSummit(stage, climb) {
 const end=Number(climb.km), length=Number(climb.length_km), gradient=Number(climb.avg_gradient)
 const start=end-length
 if(!stage.summitFinish || ![end,length,gradient].every(Number.isFinite) || length<6 || gradient<5 || start<0 || Math.abs(end-stage.distanceKm)>0.25) throw Error('Unsupported summit')
 const points=stage.profilePoints.map(p=>({...p})).sort((a,b)=>a.km-b.km)
 const elevation=k=>{
  const i=points.findIndex(p=>p.km>=k)
  if(i<0)throw Error('Missing endpoint')
  if(i===0||points[i].km===k)return points[i].elevationM
  const a=points[i-1],b=points[i]
  return a.elevationM+(b.elevationM-a.elevationM)*(k-a.km)/(b.km-a.km)
 }
 const base=elevation(start), oldEnd=elevation(end), target=base+length*gradient*10
 const delta=target-oldEnd
 const revised=[...points.filter(p=>p.km<start),{km:start,elevationM:base},...points.filter(p=>p.km>start&&p.km<end).map(p=>({...p,elevationM:p.elevationM+delta*(p.km-start)/length})),{km:end,elevationM:target},...points.filter(p=>p.km>end).map(p=>({...p,elevationM:p.elevationM+delta}))]
 const gain=p=>p.slice(1).reduce((s,v,i)=>s+Math.max(0,v.elevationM-p[i].elevationM),0)
 return {...stage,profilePoints:revised,elevationGainM:Math.round(gain(revised)),summitFinishSelectivityV1:true}
}
