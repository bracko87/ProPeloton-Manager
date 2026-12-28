import assert from "node:assert/strict";
import { reconcileOpening } from "./reconcileOpening.ts";
// Synthetic opening, omitting the unchanged peloton.
const chase = {displayCode:"C1", physicalPosition:"behind_peloton", riderIds:["a"]};
const front = (...riderIds) => ({displayCode:"B1", physicalPosition:"ahead_of_peloton", riderIds});
let seq=0;
const event=(eventType,riderIds,title="",description="") => ({
  eventType,riderIds,title,description,commentaryId:String(++seq),teamIds:["team"]
});
const frame=(kmFromStart,groups,...commentary)=>({raceProgress:{kmFromStart},groups,commentary});
const timeline={checkpoints:[
  frame(0,[]),
  frame(5.67657,[chase],event("incident",["a"])),
  frame(5.745798,[chase],event("attack",["a"],"Attack succeeds")),
  frame(5.745798,[chase],event("breakaway_formation",["a"])),
  frame(6.062964,[front("b"),chase],event("attack",["b"],"Attack succeeds")),
  frame(6.479788,[front("b"),chase]),
  frame(6.798547,[front("b","c"),chase],event("attack",["c"],"Attack succeeds")),
  frame(7.43,[front("b","c"),chase],event("race_status",["a","b","c"],"","3-rider breakaway")),
  frame(8.671202,[front("a","b","c")],event("group_merge",["a"]))
]};
const incidents={incidents:[{kmFromStart:5.67657,riderConsequences:[
  {riderId:"a",movedToLaterGroup:true,actualRejoinKm:8.671202}
]}]};
for(const change of [
 (f)=>f[3].groups.push(f[4].groups[0]),
 (f)=>f[4].commentary.splice(0,1),
 (f)=>f[2].groups.splice(0,1),
 (f)=>f[8].commentary.splice(0,1),
 (f)=>f[4].groups[0].riderIds.push("extra"),
 (f)=>f[4].groups[0].physicalPosition="behind_peloton",
 (f)=>f[3].commentary.push(f[3].commentary[0])
]) {
 const t=structuredClone(timeline);change(t.checkpoints);const before=structuredClone(t);
 assert.equal(reconcileOpening(t,incidents),false);assert.deepEqual(t,before);
}
assert.equal(reconcileOpening(timeline,{incidents:[]}),false);
const physics=t=>t.checkpoints.map(({commentary,...p})=>p);
const saved=structuredClone(physics(timeline));
assert.equal(reconcileOpening(timeline,incidents),true);
assert.deepEqual(physics(timeline),saved);
const fs=timeline.checkpoints;
assert.equal(fs[2].commentary[0].eventType,"race_status");
assert.equal(fs[3].commentary[0].eventType,"race_status");
const forms=fs.flatMap(f=>f.commentary.filter(e=>e.eventType==="breakaway_formation"));
assert.equal(forms.length,1);assert.ok(fs[4].commentary.includes(forms[0]));
assert.deepEqual(forms[0].riderIds,fs[4].groups[0].riderIds);
assert.deepEqual(fs[7].commentary[0].riderIds,fs[7].groups[0].riderIds);
assert.equal(fs[8].commentary[0].eventType,"group_merge");
const ids=fs.flatMap(f=>f.commentary.map(e=>e.commentaryId));
assert.equal(ids.length,new Set(ids).size);
assert.equal(reconcileOpening(timeline,incidents),false);
console.log("PASS");
