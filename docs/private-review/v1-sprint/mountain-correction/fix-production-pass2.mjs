import {readFileSync,writeFileSync,cpSync,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
const [source,dest]=process.argv.slice(2)
if(!source||!dest||existsSync(dest)||resolve(dest).startsWith(resolve(source)+'\\')||resolve(dest).startsWith(resolve(source)+'/'))throw Error('Use new separate destination')
const p=join('universal-race-stage-pass2-resume','index.ts')
const s=readFileSync(join(source,p),'utf8')
const a='calculationSurvivalModel: "split_pass_v4_same_full_input",\n        recoveryPolicy: "same_full_input_or_quarantine_v1",\n        scenarioPreserved: Boolean(scenarioData),'
if(s.split(a).length!==2)throw Error('Unexpected duplicate source')
cpSync(source,dest,{recursive:true,errorOnExist:true,force:false})
writeFileSync(join(dest,p),s.replace(a,'calculationSurvivalModel: "split_pass_v4_same_full_input",'))
console.log('Pass2 duplicate metadata removed; sporting core unchanged.')
