import {join} from 'node:path'
import {writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {hash,read} from './stage-pair.mjs'
const avg=a=>a.length?Number((a.reduce((s,n)=>s+n,0)/a.length).toFixed(2)):null
const quote=x=>{
  let s=String(x??'')
  if(typeof x==='string' && /^\s*[=+@-]/.test(s))s="'"+s
  return '"'+s.replaceAll('"','""')+'"'
}
function group(stage){
  const t=stage.terrainType, f=stage.finishType
  if(t==='flat'&&f==='flat_finish')return 'flat'
  if(t==='hilly')return 'hilly'
  if(t==='mountain'&&f==='flat_finish')return 'mountain-flat'
  if(t==='mountain'&&f==='summit_finish'&&stage.summitFinish)return 'mountain-summit'
  return 'control-'+t+'-'+f
}
const specialties=['Sprinter','Climber','All-rounder','Leader','Breakaway','Domestique','TT']
export function report(entries,n,out,dir,variants=['A','G']){
  const save=(file,rows)=>writeFileSync(join(dir,file+'.csv'),'\uFEFF'+rows.map(row=>row.map(quote).join(',')).join('\r\n')+'\r\n')
  const header=['stage','race','number','category']
  const audit=[[...header,'input_finish','catalog_finish','riders','official_winner_match','rank_differences','gap_differences',...variants.map(v=>v+'_raw'),...variants.map(v=>v+'_step9'),'exact_baseline']]
  const summary=[[...header,'sample','engine','runs','unique_winners','most_wins','top_winners','mean_front_before_incidents','mean_zero_gap','mean_finisher_gap_sec','mean_net_energy_used','raw_pass','step9_pass',...specialties]]
  const winners=[[...header,'sample','engine','rider','role','wins','starts','mean_rank_if_ranked','rider_id']]
  const seeds=[[...header,'seed','engine','winner','role','front_before_incidents','zero_gap','mean_gap_sec','mean_net_energy_used','raw_pass','step9_pass','raw_issues','step9_issues','error']]
  let errors=0
  for(const {key,x} of entries){
    const stage=x.src.stage
    const base=[key,x.race,x.num,group(stage)]
    const names=new Map(x.src.riders.map(r=>[r.riderId,r.snapshot.displayName]))
    const pairs=[]
    for(let i=0;i<n;i++){
      const expected=hash(x.src.engine.deterministicSeed+(i?'|terrain-v1|'+i:''))
      const pair=variants.map(v=>{
        const y=read(join(out,key+'-'+i+'-'+v+'.json'))
        assert.ok(y.id===x.id && y.n===i && y.v===v && y.seedHash===expected)
        if(y.error)errors++
        else {
          assert.equal(y.ranks.length,names.size)
          assert.equal(y.role,x.roles[y.winner])
          assert.equal(y.ranks.find(row=>row[1]===1)[0],y.winner)
        }
        seeds.push([...base,i,v,names.get(y.winner),y.role,y.front,y.zeroGap,y.meanGap,y.energyUsed,
          y.raw?.pass,y.normalized?.pass,y.raw?.issues.join('|'),y.normalized?.issues.join('|'),y.error])
        return y
      })
      pairs.push(pair)
    }
    const [a]=pairs[0]
    const byId=new Map(x.official.map(r=>[r[0],r]))
    const diff=k=>a.ranks?.filter(row=>row[k]!==byId.get(row[0])[k]).length
    const exact=diff(1)===0&&diff(2)===0&&stage.finishType===x.catalog
    audit.push([...base,stage.finishType,x.catalog,names.size,a.winner===x.official.find(r=>r[1]===1)[0],
      diff(1),diff(2),...pairs[0].map(y=>y.raw?.pass),...pairs[0].map(y=>y.normalized?.pass),exact])
    const matched=pairs.filter(p=>p.every(y=>y.raw?.pass))
    const sets={both_completed:pairs.filter(p=>p.every(y=>!y.error)),matched_raw:matched,
      matched_step9:pairs.filter(p=>p.every(y=>y.normalized?.pass)),exact_and_raw:exact?matched:[]}
    for(const [sample,list] of Object.entries(sets))for(const [index,v] of variants.entries()){
      const runs=list.map(p=>p[index])
      const counts=new Map()
      for(const r of runs)counts.set(r.winner,(counts.get(r.winner)||0)+1)
      const best=Math.max(0,...counts.values())
      const top=[...counts].filter(([,k])=>k===best).map(([id])=>names.get(id))
      summary.push([...base,sample,v,runs.length,counts.size,best,top.join(' | '),
        ...['front','zeroGap','meanGap','energyUsed'].map(k=>avg(runs.map(r=>r[k]))),
        runs.filter(r=>r.raw.pass).length,runs.filter(r=>r.normalized.pass).length,
        ...specialties.map(s=>runs.filter(r=>r.role===s).length)])
      const ranks=new Map([...names.keys()].map(id=>[id,[]]))
      for(const r of runs)for(const [id,rank] of r.ranks)if(Number.isFinite(rank))ranks.get(id).push(rank)
      for(const [id,name] of names)winners.push([...base,sample,v,name,x.roles[id],counts.get(id)||0,
        runs.length,avg(ranks.get(id)),id])
    }
  }
  save('validation',audit)
  save('stages',summary)
  save('riders',winners)
  save('seeds',seeds)
  return errors
}
