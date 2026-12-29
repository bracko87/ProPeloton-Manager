from pathlib import Path
p=Path(__file__).resolve().parent
s=(p/'africa-selectivity-controlled-bridge-fix-catch-local.ts').read_text(encoding='utf-8')
a='const result=runRaceEngine(input)'
assert s.count(a)==1
s=s.replace(a,a+'''
 const classification=result.finishResolution.classification.filter(r=>r.status==='finished')
 if(['NEW-035-S2','NEW-078-S1','NEW-004-S1'].some(k=>key.startsWith(k))){
 const roles=['Leader','Sprinter','Climber','TT','Breakaway','Domestique']
 const groups=roles.map((role,index)=>{
 const rows=classification.filter(r=>{const m=/^expanded-rider-(\\d+)$/.exec(r.riderId);return m!==null&&(Number(m[1])-1)%6===index})
 return {role,count:rows.length,meanRank:rows.length?rows.reduce((a,r)=>a+r.rank,0)/rows.length:null,meanGap:rows.length?rows.reduce((a,r)=>a+r.gapSeconds,0)/rows.length:null,winningTime:rows.filter(r=>r.gapSeconds===0).length,top10:rows.filter(r=>r.rank<=10).length}
 })
 console.log(JSON.stringify({key,roleDiagnostic:groups,classification:classification.map(r=>({id:r.riderId,rank:r.rank,gap:r.gapSeconds}))}))
 }
''')
(p/'africa-mountain-role-local.ts').write_text(s,encoding='utf-8')
print('Mountain role diagnostic runner generated')
