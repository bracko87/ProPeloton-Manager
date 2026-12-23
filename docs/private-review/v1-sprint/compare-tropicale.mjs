// Offline diagnostic only. No Supabase client, writes, or publication.
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const [fixture, candidate, legacy] = process.argv.slice(2)
if (!fixture || !candidate || !legacy) throw Error('Usage: deno run --allow-read --allow-net compare-tropicale.mjs fixture.json candidate-line.ts legacy-engine.ts')
const raw = JSON.parse(readFileSync(fixture,'utf8'))
const input = Array.isArray(raw) ? raw[0].input : raw.input ?? raw
if(input.stage.stageId !== 'dcdbf6b3-3648-44c3-ace9-a11d6120f32e' || input.riders.length !== 106) throw Error('Unexpected frozen fixture')
const load = p => import(p.startsWith('https://') ? p : pathToFileURL(resolve(p)).href)
const old = await load(legacy)
const next = await load(candidate)
for (const [label, core, flag, profile] of [
 ['legacy-original',old,false,false],
 ['version-I-original',next,false,false],
 ['version-I-flag-only',next,true,false],
 ['version-I-profile-only',next,false,true],
 ['version-I-profile-and-flag',next,true,true]
]) {
 try {
 const x = structuredClone(input)
 x.stage.summitFinishSelectivityV1 = flag
 if(profile) {
 // Hypothesis only: match registered final climb 11.8 km at 6.4%.
 const start = 126.2, base = 405
 x.stage.profilePoints = x.stage.profilePoints.filter(p=>p.km<start && p.km<126)
 x.stage.profilePoints.push({km:start,elevationM:base},{km:130,elevationM:648.2},{km:134,elevationM:904.2},{km:138,elevationM:1160.2})
 }
 const result = core.runRaceEngine(x)
 const rows = result.finishResolution.classification.filter(r=>r.status==='finished')
 const gaps = rows.map(r=>r.gapSeconds)
 console.log(JSON.stringify({label,finishers:rows.length,sameTime:gaps.filter(g=>g===0).length,within40:gaps.filter(g=>g<=40).length,maxGap:Math.max(...gaps),top10:rows.slice(0,10).map(r=>({riderId:r.riderId,gap:r.gapSeconds})),replay:result.replaySynchronization?.passed}))
 } catch(e) { console.error(label,String(e)); process.exitCode=1 }
}
