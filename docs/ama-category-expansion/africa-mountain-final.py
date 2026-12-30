from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-summit-positive-local.ts').read_text(encoding='utf-8')
a='assert.deepEqual(runRaceEngine(probe),out)'
assert s.count(a)==1
s=s.replace(a,a+'''
 const official=out.finishResolution.classification.filter(x=>x.status==='finished')
 const groups=out.replayTimeline.checkpoints.at(-1)!.groups
 const ids=groups.flatMap(g=>g.riderIds)
 assert.equal(new Set(ids).size,ids.length)
 assert.deepEqual([...ids].sort(),official.map(x=>x.riderId).sort())
 for(const g of groups){
 const members=official.filter(x=>g.riderIds.includes(x.riderId))
 assert.equal(new Set(members.map(x=>x.gapSeconds)).size,1)
 }
 assert.deepEqual([...groups[0].riderIds].sort(),official.filter(x=>x.gapSeconds===0).map(x=>x.riderId).sort())
 assert.equal(official.filter(x=>x.gapSeconds===0).length,flag?10:50)
 console.log(JSON.stringify({finalMembershipCheck:'PASS',flag,riders:ids.length,groups:groups.length}))
''')
(p/'africa-mountain-final-local.ts').write_text(s,encoding='utf-8')
print('Final mountain regression generated')
