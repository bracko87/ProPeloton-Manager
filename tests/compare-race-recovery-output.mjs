import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const [baselinePath,candidatePath]=process.argv.slice(2);
assert.ok(baselinePath&&candidatePath,'Usage: node tests/compare-race-recovery-output.mjs baseline.json candidate.json');
const baseline=JSON.parse(readFileSync(baselinePath,'utf8'));
const candidate=JSON.parse(readFileSync(candidatePath,'utf8'));
for(const key of ['summary','finishResolution','replayTimeline']){
 assert.ok(Object.hasOwn(baseline,key)&&Object.hasOwn(candidate,key),'Missing '+key);
 assert.deepStrictEqual(candidate[key],baseline[key],key+' changed');
}
console.log('PASS incident summary, official finish and complete replay equivalence');
console.log('Baseline SHA256: '+createHash('sha256').update(JSON.stringify(baseline)).digest('hex'));
