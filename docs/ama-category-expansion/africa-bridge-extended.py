from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-selectivity-local.ts').read_text(encoding='utf-8')
assert 'runRaceEngine.gradient-candidate.ts' in s
s=s.replace("import { buildProductionUniversalRaceOutput }", "import { runRaceEngine as runBridgeEngine } from '../../src/universal-race-engine/runRaceEngine.bridge-candidate.ts'\nimport { buildProductionUniversalRaceOutput }")
s=s.replace('const result=runRaceEngine(input)', '''const original=runRaceEngine(input)
 const result=runBridgeEngine(input)
 assert.deepEqual(result.finishResolution,original.finishResolution)
 assert.deepEqual(result.difficulty,original.difficulty)
 assert.deepEqual(result.terrain,original.terrain)
 assert.deepEqual(result.intermediatePointBattles,original.intermediatePointBattles)
 const fullOutputIdentical=JSON.stringify(original)===JSON.stringify(result)''')
s=s.replace('assert.deepEqual(runRaceEngine(input),result)','assert.deepEqual(runBridgeEngine(input),result)')
s=s.replace('rows.push({key,intent:', 'rows.push({key,fullOutputIdentical,officialResultsIdentical:true,intent:')
s=s.replace('production_status:\'NOT_APPROVED\'}))','fullOutputIdentical:rows.filter(x=>x.fullOutputIdentical).length,officialResultsIdentical:rows.filter(x=>x.officialResultsIdentical).length,production_status:\'NOT_APPROVED\'}))')
assert 'const original=runRaceEngine(input)' in s and 'officialResultsIdentical:true' in s
(p/'africa-bridge-extended-local.ts').write_text(s,encoding='utf-8')
print('42-stage cross-engine regression runner generated')
