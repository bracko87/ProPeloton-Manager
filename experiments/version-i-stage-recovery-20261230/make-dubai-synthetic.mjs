import fs from 'node:fs';
const total=57921558;
const actual=[];
const rem=total-actual.reduce((a,b)=>a+b,0),remaining=99-actual.length;
const sizes=[...actual,...Array.from({length:remaining},(_,i)=>Math.floor(rem/remaining)+(i<rem%remaining?1:0))];
const stage='86043887-0e85-4f47-b017-2fce99b2ce5f',race='11111111-1111-4111-8111-111111111111';
const input={engine:{engineKey:'ppm_universal_race_v1',engineVersion:'1'},stage:{stageId:stage},race:{raceId:race}};
const row={riderId:'22222222-2222-4222-8222-222222222222',value:1};
const output={contractVersion:'universal_race_stage_output_v1',engineKey:'ppm_universal_race_v1',engineVersion:'1',stageId:stage,raceId:race,universalResult:{validationPassed:true},applicationManifest:{contractVersion:'universal_phase11_application_manifest_v1',readyForApplication:true,persistenceApplied:false,riderStateRows:[row]},syntheticPadding:''};
let raw=JSON.stringify(output);raw=raw.replace('"syntheticPadding":""','"syntheticPadding":"'+ 'a'.repeat(total-Buffer.byteLength(raw))+'"');
fs.mkdirSync('private/synthetic/dubai',{recursive:true});fs.writeFileSync('private/synthetic/dubai-input.json',JSON.stringify(input));let off=0;for(let i=0;i<sizes.length;i++){fs.writeFileSync('private/synthetic/dubai/'+String(i).padStart(3,'0')+'.jsonpart',raw.slice(off,off+sizes[i]));off+=sizes[i];}
console.log('Synthetic only: '+off+' bytes');
