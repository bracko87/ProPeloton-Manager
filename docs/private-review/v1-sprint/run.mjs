import {readFileSync,writeFileSync,renameSync,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {simulate} from './simulate.mjs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'

export function inputs(dir) {
  function read(suffix) {
    return JSON.parse(readFileSync(join(dir,'coffee-stage4'+suffix+'.json'),'utf8').replace(/^\uFEFF/,''))
  }
  const input=read('-calculation'),source=read(''),lookup=read('-roles')
  const roles=new Map(lookup.map(x=>[x.riderId,x.specialization]))
  assert.equal(roles.size,lookup.length,'Duplicate rider role')
  assert.equal(input.stage.stageId,source.stage.stageId)
  assert.equal(input.engine.deterministicSeed,source.engine.deterministicSeed)
  assert.equal(input.riders.length,roles.size)
  assert.equal(typeof input.engine.deterministicSeed,'string')
  const ids=x=>x.riders.map(r=>r.riderId).sort()
  assert.deepEqual(ids(input),ids(source))
  assert.deepEqual(ids(input),[...roles.keys()].sort())
  for(const role of roles.values()) assert.ok(['Leader','Climber','Sprinter','All-rounder','TT','Domestique','Breakaway'].includes(role),'Unknown specialization')
  return {input,source,roles}
}
export async function batch(dir,out,paths,tasks) {
  const data=inputs(dir)
  const engines={}
  for(const [variant,i] of tasks){
    const target=join(out,variant+'-'+i+'.json')
    if(existsSync(target))continue
    engines[variant]??=await import(pathToFileURL(resolve(paths[variant])).href)
    const {input,source,roles}=structuredClone(data)
    if(i>0) input.engine.deterministicSeed=source.engine.deterministicSeed=
      data.input.engine.deterministicSeed+'|terrain-v1|'+i
    if(variant!=='A'&&variant!=='B') for(const snapshot of [input,source])
      for(const rider of snapshot.riders) rider.terrainSpecialization=roles.get(rider.riderId)
    const seedHash=createHash('sha256').update(input.engine.deterministicSeed).digest('hex')
    const result=simulate(engines[variant],input,source,roles)
    writeFileSync(target+'.tmp',JSON.stringify({variant,i,seedHash,...result}))
    renameSync(target+'.tmp',target)
    if(i%10===0) console.log(variant,i,'raw',result.raw.pass,'normalized',result.normalized.pass)
  }
}
