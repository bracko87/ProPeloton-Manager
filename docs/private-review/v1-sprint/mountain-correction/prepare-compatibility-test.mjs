import {readFileSync,writeFileSync,cpSync,existsSync} from 'node:fs'
import {join,resolve} from 'node:path'
const [source,dest]=process.argv.slice(2)
if(!source||!dest||existsSync(dest)||resolve(dest).startsWith(resolve(source)+'\\')||resolve(dest).startsWith(resolve(source)+'/'))throw Error('Use a new separate destination')
const safe='universal-race-stage-safe-resume'
const replace=(s,a,b)=>{if(s.split(a).length!==2)throw Error('Unexpected source: '+a);return s.replace(a,b)}
const files={}
for(const name of ['line.ts','line.original.ts']){
 const p=join(safe,name)
 let s=readFileSync(join(source,p),'utf8')
 s=replace(s,'input.weather.windKmh ?? 0','input.weather?.windKmh ?? 0')
 s=replace(s,'const eventByCheckpointId = new Map(','const eventByCheckpointId = new Map<string, UniversalIntermediatePointFinalizationSummary[\'replayEvents\'][number]>(')
 s=replace(s,'eventType:"race_status",title:"Race positions updated"','eventType:"race_status" as const,title:"Race positions updated"')
 files[p]=s
}
const director=join(safe,'roadScenarioPhysicalDirectorV1.ts')
files[director]=replace(readFileSync(join(source,director),'utf8'),'readonly commands?: Readonly<Record<string, unknown>>','readonly commands?: object')
const pass=join('universal-race-stage-pass2-resume','index.ts')
files[pass]=replace(readFileSync(join(source,pass),'utf8').replace(/\r\n/g,'\n'),'calculationSurvivalModel: "split_pass_v4_same_full_input",\n        recoveryPolicy: "same_full_input_or_quarantine_v1",\n        scenarioPreserved: Boolean(scenarioData),','calculationSurvivalModel: "split_pass_v4_same_full_input",')
cpSync(source,dest,{recursive:true,errorOnExist:true,force:false})
for(const [p,s] of Object.entries(files))writeFileSync(join(dest,p),s)
writeFileSync(join(dest,'PRIVATE-NOT-FOR-DEPLOYMENT.txt'),'Compatibility test copy; original source package retained; not deployable.')
console.log('Compatibility test copy prepared; run all four Deno checks.')
