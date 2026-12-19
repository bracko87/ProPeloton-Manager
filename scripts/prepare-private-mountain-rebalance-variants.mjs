// Local-only candidate source generator. No database or deployment operations.
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync, existsSync } from 'node:fs';
import { resolve } from 'node:path';
function applyCandidate(source, label) {
  const changes = [
    ["Math.max(0, 60 - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          (input.stage.terrainType === 'hilly' ? 0.16 : 0.24)", "Math.max(0, (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 70 : 60) - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 0.32 : input.stage.terrainType === 'hilly' ? 0.16 : 0.24)"],
    ["effort.hardness *\n          0.045\n        const holdScore", "effort.hardness *\n          (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 0.09 : 0.045)\n        const holdScore"],
    [": clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore", ": input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish'\n          ? clamp(7.5 - effort.hardness * 5, 2.5, 7.5)\n          : clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore"]
  ]
  // Older fallback cores use a fixed 0.24 penalty. Preserve it outside the candidate terrain.
  const fixedBefore = "Math.max(0, 60 - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          0.24";
  if (label.startsWith('runRaceEngineRunnerFallbackPointCrossingV1.ts') || label.startsWith('runRaceEnginePass2FallbackPointCrossingV1.ts')) {
    if (source.split(changes[0][0]).length === 1 && source.split(fixedBefore).length === 2) {
      changes[0] = [fixedBefore, "Math.max(0, (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 70 : 60) - clamp(rider.climbing, 1, 100)) *\n          effort.hardness *\n          (input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish' ? 0.32 : 0.24)"];
    }
  }
  const fixedWindow = "const holdWindow = clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore";
  if (label.startsWith('runRaceEngineRunnerFallbackPointCrossingV1.ts') || label.startsWith('runRaceEnginePass2FallbackPointCrossingV1.ts')) {
    if (source.split(changes[2][0]).length === 1 && source.split(fixedWindow).length === 2) {
      changes[2] = [fixedWindow, "const holdWindow = input.stage.terrainType === 'mountain' && input.stage.finishType === 'flat_finish'\n      ? clamp(7.5 - effort.hardness * 5, 2.5, 7.5)\n      : clamp(10.5 - effort.hardness * 7, 3.5, 10.5)\n    const requiredHoldScore"];
    }
  }
  for (const [index, [before, after]] of changes.entries()) {
    const matches=source.split(before).length-1;
    if(matches!==1) {
      const lines=source.split('\n');
      const needle=['lowClimberPressure','strongClimberSupport','const holdWindow'][index];
      const hits=lines.flatMap((line,i)=>line.includes(needle)?[lines.slice(Math.max(0,i-3),i+12).join('\n')]:[]);
      throw new Error(label+' patch '+(index+1)+' matches='+matches+'\n'+hits.slice(0,4).join('\n---\n'));
    }
    source = source.replace(before, after)
  }
  return source
}



const direct='f86091cd650f33c1cacb8e62eb8953bafd4f9f27';
const sources=[
 [direct,'runRaceEngineDirectWorkerPointCrossingV1.ts'],
 [direct,'runRaceEngineRunnerFallbackPointCrossingV1.ts'],
 [direct,'runRaceEnginePass2FallbackPointCrossingV1.ts'],
 ['10aa4634882d0c8619a65c03595b960bde1c3996','runRaceEngineReplayCpuOptimizedPointCrossingV1.ts'],
];
const verifyOnly=process.argv.includes('--verify-only');
const dir=resolve('.mountain-rebalance-private-variants');
if(!verifyOnly && existsSync(dir)) throw new Error('Output directory already exists; preserve previous review artifacts');
const outputs=sources.map(([sha,name])=>{
 const source=execFileSync('git',['show',sha+':src/universal-race-engine/'+name],{encoding:'utf8',maxBuffer:32*1024*1024});
 return {sha,name,source:applyCandidate(source, name+' @ '+sha)};
});
if(!verifyOnly) mkdirSync(dir);
for(const {sha,name,source} of outputs){
 if(!verifyOnly) writeFileSync(resolve(dir,name),source,{flag:'wx'});
 console.log('PATCH VERIFIED',sha,name);
}
console.log('Private review sources only; imports and worker compatibility still require validation.');
