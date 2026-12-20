import {readFileSync,writeFileSync} from 'node:fs'
import {join} from 'node:path'
import assert from 'node:assert/strict'
const mean=a=>a.length?Number((a.reduce((s,n)=>s+n,0)/a.length).toFixed(2)):null
function stats(runs){
  const count=fn=>runs.filter(fn).length
  const winner=x=>x.top20[0]
  const wins={}
  for(const x of runs) wins[winner(x).role]=(wins[winner(x).role]??0)+1
  const perRole={}
  for(const role of new Set(runs[0]?.rows.map(x=>x.role))){
    const riders=runs.flatMap(x=>x.rows.filter(r=>r.role===role&&r.status==='finished'))
    perRole[role]={finishes:riders.length,meanGap:mean(riders.map(r=>r.gap)),
      zeroGap:riders.filter(r=>r.gap===0).length,
      podium:riders.filter(r=>r.rank<=3).length}
  }
  return {runs:runs.length,wins,meanZeroGap:mean(runs.map(x=>x.zeroGap)),
    rawPass:count(x=>x.raw.pass),normalizedPass:count(x=>x.normalized.pass),
    failedAfterNormalization:runs.filter(x=>!x.normalized.pass).map(x=>x.i),perRole}
}
export function summarize(out,n,variants){
  const data={}
  for(const v of variants) data[v]=Array.from({length:n},(_,i)=>{
    const x=JSON.parse(readFileSync(join(out,v+'-'+i+'.json'),'utf8'))
    assert.equal(x.i,i)
    assert.equal(x.variant,v)
    if(v!=='A')assert.equal(x.seedHash,data.A[i].seedHash)
    return x
  })
  assert.equal(new Set(data.A.map(x=>x.seedHash)).size,n)
  const report={all:{},matchedNormalized:{},matchedRaw:{}}
  for(const v of variants){
    report.all[v]=stats(data[v])
    for(const [name,field] of [['matchedRaw','raw'],['matchedNormalized','normalized']]){
      report[name][v]=stats(data[v].filter(x=>Array.from(variants).every(k=>data[k][x.i][field].pass)))
    }
  }
  writeFileSync(join(out,'summary.json'),JSON.stringify(report,null,2))
  for(const [k,r] of Object.entries(report.all))console.log(k,r.runs,r.wins,r.meanZeroGap,r.rawPass,r.normalizedPass)
  return report
}
