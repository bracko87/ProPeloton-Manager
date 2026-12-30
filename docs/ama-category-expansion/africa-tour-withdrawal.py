from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-tour-classification-local.ts').read_text(encoding='utf-8')
def replace(a,b):
 global s
 assert s.count(a)==1,a
 s=s.replace(a,b)
replace('const ids=[\'NEW-014\',\'NEW-035\',\'NEW-056\',\'NEW-066\',\'NEW-077\',\'NEW-088\',\'NEW-099\',\'NEW-110\',\'NEW-121\']',"const ids=['NEW-014','NEW-035','NEW-056','NEW-077']")
replace('bonus:number,stages:number','bonus:number,stages:number,rankSum:number')
replace('bonus:0,stages:0','bonus:0,stages:0,rankSum:0')
replace('t.stages++','t.stages++;t.rankSum+=r.rank??9999')
replace('a.time-b.time||a.riderId.localeCompare(b.riderId)','a.time-b.time||a.rankSum-b.rankSum||a.riderId.localeCompare(b.riderId)')
replace('standings.slice().sort((a,b)=>b.points','standings.filter(x=>x.points>0).sort((a,b)=>b.points')
replace('standings.slice().sort((a,b)=>b.kom','standings.filter(x=>x.kom>0).sort((a,b)=>b.kom')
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
replace('assert.equal(rows.length,22)','assert.equal(rows.length,12)')
(p/'africa-tour-withdrawal-local.ts').write_text(s,encoding='utf-8')
print('African tour withdrawal runner generated')
