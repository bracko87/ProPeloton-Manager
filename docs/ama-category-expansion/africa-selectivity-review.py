from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-bulk-engine-local.ts').read_text(encoding='utf-8')
s=s.replace('assert.equal(stages.length,38)','assert.equal(stages.length,42)')
s=s.replace("const stages=JSON.parse(readFileSync(process.argv[2],'utf8'))","const stages=[...JSON.parse(readFileSync(process.argv[2],'utf8')),...JSON.parse(readFileSync(process.argv[4],'utf8'))]")
s=s.replace('profileType:null,terrainPercentages:',"profileType:null,finishType:s.finish_characteristic==='uphill'?'uphill_finish':'flat_finish',summitFinish:false,terrainPercentages:")
s=s.replace('rows.push({key,passed:true,finished:',"""const gaps=finished.map(x=>x.gapSeconds)
 assert.ok(gaps.every(x=>typeof x==='number'&&Number.isFinite(x)&&x>=0))
 rows.push({key,intent:s.terrain_intent,finish:s.finish_characteristic,finishMode:result.finishResolution.finishMode,winnerGroup:gaps.filter(x=>x===0).length,top10Gap:gaps[9],medianGap:gaps[Math.floor(gaps.length/2)],maxGap:Math.max(...gaps),passed:true,finished:""")
s=s.replace("console.log(JSON.stringify({key,passed:rows.at(-1).passed,error:rows.at(-1).error}))","const row=rows.at(-1); console.log(JSON.stringify({key,passed:row.passed,error:row.error,intent:row.intent,finish:row.finish,finishMode:row.finishMode,difficulty:row.difficulty?.score,finishDifficulty:row.difficulty?.components.finishProfile,winnerGroup:row.winnerGroup,top10Gap:row.top10Gap,medianGap:row.medianGap,maxGap:row.maxGap}))")
(p/'africa-selectivity-local.ts').write_text(s,encoding='utf-8')
print('Corrected finish and selectivity runner generated')
