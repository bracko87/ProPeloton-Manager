from pathlib import Path
p=Path(__file__).resolve().parent
s=(p.parent.parent/'src/universal-race-engine/runRaceEngine.catch-candidate.ts').read_text(encoding='utf-8')
a=s.index('  const applyReplayFrontCatchCommits = (')
b=s.index('  type ReplayCheckpointDefinition',a)
fn=s[a:b]
assert 'deterministicRound' not in fn
out="""import assert from 'node:assert/strict'
type UniversalPhase5GroupSnapshot = {displayCode:string;physicalLineageId:string|null;riderIds:string[];gapSeconds:number;groupOrder:number}
"""+fn+"""
const g=(displayCode:string,physicalLineageId:string|null,riderIds:string[],gapSeconds:number,groupOrder:number)=>({displayCode,physicalLineageId,riderIds,gapSeconds,groupOrder})
const source=[g('B1','front',['leader'],0,1),g('F2','bridge',['a','b'],20,2),g('P',null,['p'],30,3),g('C31',null,['detached'],50,4)]
const live=(groups:UniversalPhase5GroupSnapshot[],lineage:string)=>groups.find(g=>g.physicalLineageId===lineage)?.riderIds??[]
const commits=[{physicalLineageId:'bridge',riderIds:live(source,'bridge')}]
const merged=[g('B1','front',['leader','a'],0,1),g('F2','bridge',['b'],20,2),...source.slice(2)]
for(const input of [source,merged]){
 const result=applyReplayFrontCatchCommits(input,commits)
 assert.deepEqual(result.find(g=>g.displayCode==='P')?.riderIds,['a','b','p'])
 assert.deepEqual(result.find(g=>g.displayCode==='C31')?.riderIds,['detached'])
 assert.equal(new Set(result.flatMap(g=>g.riderIds)).size,5)
 assert.equal(result.flatMap(g=>g.riderIds).length,5)
 assert.deepEqual(applyReplayFrontCatchCommits(result,commits),result)
}
assert.deepEqual(applyReplayFrontCatchCommits(source,[{physicalLineageId:'missing',riderIds:live(source,'missing')}]),source)
console.log(JSON.stringify({passed:3,failed:0,scope:'isolated catch commit helper with synthetic precomputed live membership',fullEngineSimultaneousCoverage:false}))
"""
(p/'africa-catch-edge-local.ts').write_text(out,encoding='utf-8')
print('Isolated catch commit edge runner generated')
