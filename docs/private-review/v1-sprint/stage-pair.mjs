import {simulate} from './simulate.mjs'
import {readFileSync,writeFileSync,renameSync,existsSync} from 'node:fs'
import {join} from 'node:path'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
export const hash=s=>createHash('sha256').update(s).digest('hex')
export const read=file=>JSON.parse(readFileSync(file,'utf8'))
export const label=n=>String(n).padStart(2,'0')
export function validate(x){
  const {src,roles,id,official}=x
  assert.ok(id && x.run && src.engine.deterministicSeed)
  assert.equal(src.stage.stageId,id)
  assert.equal(src.stage.stageFormat,'road_race')
  const ids=src.riders.map(r=>r.riderId).sort()
  assert.deepEqual(ids,Object.keys(roles).sort())
  assert.deepEqual(ids,official.map(r=>r[0]).sort())
  assert.equal(official.filter(r=>r[1]===1).length,1)
  for(const r of Object.values(roles))
    assert.ok(['Leader','Climber','Sprinter','All-rounder','TT','Domestique','Breakaway'].includes(r))
}
export function runPair(x,n,engines,out,key){
  const seed=x.src.engine.deterministicSeed+(n?'|terrain-v1|'+n:'')
  const seedHash=hash(seed)
  const roles=new Map(Object.entries(x.roles))
  for(const v of Object.keys(engines)){
    const file=join(out,key+'-'+n+'-'+v+'.json')
    if(existsSync(file)){
      const y=read(file)
      assert.ok(y.id===x.id && y.n===n && y.v===v && y.seedHash===seedHash)
      if(!y.error)continue
    }
    const c=engines[v]
    const src=structuredClone(x.src)
    const calc=c.applyUniversalPhase9ModifiersToInput(src,c.buildUniversalPhase9ModifierSummary(src))
    src.engine.deterministicSeed=calc.engine.deterministicSeed=seed
    if(v==='G'||v==='H'||v==='I')for(const s of [src,calc])for(const r of s.riders)r.terrainSpecialization=x.roles[r.riderId]
    const result={id:x.id,n,v,seedHash}
    try{
      const data=simulate(c,calc,src,roles,true)
      const riders=data.rows.filter(r=>r.status==='finished')
      assert.equal(new Set(riders.map(r=>r.rank)).size,riders.length)
      assert.ok(riders.every(r=>Number.isFinite(r.finishEnergy)&&Number.isFinite(r.start)))
      const winner=data.top20[0]
      const firstGroup=Math.min(...data.rows.map(r=>r.group).filter(Number.isFinite))
      assert.ok(Number.isFinite(firstGroup))
      const mean=arr=>arr.reduce((a,b)=>a+b,0)/arr.length
      Object.assign(result,{winner:winner.id,role:winner.role,raw:data.raw,normalized:data.normalized,
        front:data.rows.filter(r=>r.group===firstGroup).length,zeroGap:data.zeroGap,
        meanGap:mean(riders.map(r=>r.gap)),energyUsed:mean(riders.map(r=>r.start-r.finishEnergy)),
        rankMatches:n===0?x.official.filter(([id,rank])=>rank!=null&&data.rows.some(r=>r.id===id&&r.rank===rank)).length:null,
        ranks:data.rows.map(r=>[r.id,r.rank,r.gap])})
    }catch(e){result.error=String(e.message).slice(0,350);console.error(key,n,v,result.error)}
    writeFileSync(file+'.tmp',JSON.stringify(result))
    renameSync(file+'.tmp',file)
  }
}
