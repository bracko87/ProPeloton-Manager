import assert from 'node:assert/strict'
import { build } from 'esbuild'
import { readFile, mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const dir = await mkdtemp(join(tmpdir(),'ppm-ai-tt-'))
try {
 const source = resolve('src/universal-race-engine/buildProductionRaceInput.ts')
 const contents = await readFile(source,'utf8')
 const out = join(dir,'adapter.mjs')
 await build({stdin:{contents:contents+'\nexport { productionModifiers };\n',resolveDir:resolve('src/universal-race-engine'),sourcefile:source,loader:'ts'},bundle:true,platform:'node',format:'esm',outfile:out})
 const {productionModifiers:m} = await import(pathToFileURL(out).href)
 const row = {preparation_applied:false,equipment_engine_stage_bonus_pct:-12}
 for(const stage of ['individual_time_trial','team_time_trial','pair_time_trial','prologue']){
  assert.equal(m(row,stage,true).equipmentStagePerformancePct,0,stage)
  assert.equal(m(row,stage,false).equipmentStagePerformancePct,-12,stage)
  assert.equal(m({...row,equipment_engine_stage_bonus_pct:8},stage,true).equipmentStagePerformancePct,8,stage)
 }
 assert.equal(m(row,'road_race',true).equipmentStagePerformancePct,-12)
 console.log('PASS 13 AI time-trial and road equipment policy assertions')
} finally { await rm(dir,{recursive:true,force:true}) }
