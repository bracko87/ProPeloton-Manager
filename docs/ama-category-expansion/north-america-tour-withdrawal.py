from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'north-america-tour-classification-local.ts').read_text(encoding='utf-8')
def replace(a,b):
 global s
 assert s.count(a)==1,a
 s=s.replace(a,b)
replace(' const fatigue=new Map',' let withdrawn:string|undefined\n const fatigue=new Map')
replace(' const row={stageId',''' if(s.stage===1){
 withdrawn=gc[0].riderId
 }else{
 assert.ok(withdrawn)
 assert.ok(!finished.some(x=>x.riderId===withdrawn))
 assert.ok(!totals.has(withdrawn))
 assert.ok(!gc.some(x=>x.riderId===withdrawn))
 assert.ok(!sprint.some(x=>x.riderId===withdrawn))
 assert.ok(!mountain.some(x=>x.riderId===withdrawn))
 assert.equal(input.riders.find(x=>x.riderId===withdrawn)?.startStatus,'dns')
 console.log(JSON.stringify({withdrawalCheck:'PASS',stageId,withdrawn,newLeader:gc[0].riderId,eligible:gc.length}))
 }
 const row={stageId''')
replace(' rows.push(row);console.log(JSON.stringify(row))',' rows.push(row);console.log(JSON.stringify(row))\n if(s.stage===1&&withdrawn)eliminated.add(withdrawn)')
(p/'north-america-tour-withdrawal-local.ts').write_text(s,encoding='utf-8')
print('North American tour withdrawal runner generated')
