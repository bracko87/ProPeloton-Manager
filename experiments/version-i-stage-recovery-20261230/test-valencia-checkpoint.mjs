import fs from 'node:fs';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { reconcileBridgeIncidentCommentary } from './reconcile-bridge-incident-commentary.mjs';
const { applyUniversalBreakawayRecoveryV2 } = await import(process.env.BREAKAWAY_URL ?? new URL('./private/applyUniversalBreakawayRecoveryV2.mjs',import.meta.url).href);
const core = await import(process.env.CORE_URL ?? new URL('./private/deployed/line.ts',import.meta.url).href);
const raw=fs.readFileSync(new URL('./private/valencia.json',import.meta.url),'utf8');
const ordered=(v)=>Array.isArray(v)?v.map(ordered):v&&typeof v==='object'?Object.fromEntries(Object.keys(v).sort((a,b)=>Buffer.byteLength(a)-Buffer.byteLength(b)||Buffer.compare(Buffer.from(a),Buffer.from(b))).map(k=>[k,ordered(v[k])])):v;
function run(cp,tag){
 const {calculationInput:i,riderReadiness:r,roadCommandResolution:c,intermediatePointFinalization:p,groupAndTimeResolution:g,finishResolution:f,phase10Incidents:inc,replayTimeline:t,roadRaceResolution:road,difficulty:d}=cp;
 const sync=core.buildUniversalReplaySynchronizationSummary(i,r,c,p,g,f,inc,t,road);
 const post=applyUniversalBreakawayRecoveryV2(core.buildUniversalPostStageUpdateSummary(i,d,r,c,road,p,f,inc,t,sync),road,i.stage.distanceKm);
 const phase9=core.buildUniversalPhase9AcceptanceReport(cp.sourceInput,i,cp.phase9Modifiers,post);
 const acc=core.buildUniversalPhase78AcceptanceReport(i,f,t,sync,post);
 console.log(JSON.stringify({tag,frames:t.checkpoints.length, synchronized:sync.synchronized,issueCount:sync.issues.length,issueTypes:[...new Set(sync.issues.map(x=>x.split(':')[0]))],accepted:acc.passed,acceptanceIssues:acc.issues,phase9:phase9.passed},null,2)); return {sync,acc,phase9};
}
const cp=JSON.parse(raw);
run(cp,'original');
const s=ordered(cp);for(const frame of s.replayTimeline.checkpoints){if(Array.isArray(frame.activeCommands))frame.activeCommands=frame.activeCommands.map(c=>({riderId:c.riderId,teamId:c.teamId,phaseNumber:c.phaseNumber,stageRole:c.stageRole,savedCommand:c.savedCommand,resolvedCommand:c.resolvedCommand,resolvedSource:c.resolvedSource,behaviour:c.behaviour}));}
const final=s.replayTimeline.checkpoints.at(-1);if(Array.isArray(final.groups))final.groups=final.groups.map(g=>({groupCode:g.groupCode,displayCode:g.displayCode,physicalLineageId:g.physicalLineageId??null,physicalPosition:g.physicalPosition,colorKey:g.colorKey,riderIds:g.riderIds}));
const pristine=structuredClone(s);
const baseline=run(s,'sharded'); assert.equal(baseline.sync.issues.length,13); assert.equal(baseline.acc.passed,false);
const sportingDigest=c=>createHash('sha256').update(JSON.stringify({...c,replayTimeline:{...c.replayTimeline,checkpoints:c.replayTimeline.checkpoints.map(({commentary,...f})=>f)}})).digest('hex');
const before=sportingDigest(s); const repaired=reconcileBridgeIncidentCommentary(s.replayTimeline,s.phase10Incidents.incidents); assert.equal(repaired,13); assert.equal(sportingDigest(s),before); assert.equal(reconcileBridgeIncidentCommentary(s.replayTimeline,s.phase10Incidents.incidents),0); const after=run(s,'corrected'); assert.equal(after.sync.synchronized,true); assert.equal(after.acc.passed,true); assert.equal(after.phase9.passed,true); console.log('PASS: replay-only correction, unchanged sporting digest '+before+'; idempotent');
const invalid=structuredClone(pristine); const count=reconcileBridgeIncidentCommentary(invalid.replayTimeline,[]); assert.equal(count,0); const blocked=run(invalid,'no incident evidence');assert.equal(blocked.acc.passed,false);assert.equal(blocked.sync.issues.length,13); console.log('PASS: missing evidence does not bypass guard');
