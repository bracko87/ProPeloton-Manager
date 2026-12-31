import test from "node:test";
import assert from "node:assert/strict";
import { readSavedStageTactics } from "./savedStageTactics.mjs";
const wrapped = (ttPlan, nativeRiders = {}) => ({
  team_strategy: "balanced",
  team_tactic_json: {
    plan: "balanced",
    tt_plan: ttPlan,
    tt_team_tactic_plan: ttPlan,
    tt_individual_tactics_by_rider: nativeRiders,
  },
  rider_individual_tactics_json: {},
});
for (const plan of ["tt_fast_start", "tt_negative_split", "tt_all_out", "tt_balanced_pace"]) {
  test("TT RPC save/reload retains " + plan, () => {
    const saved = JSON.parse(JSON.stringify(wrapped(plan)));
    assert.equal(readSavedStageTactics(saved, true).teamPlan, plan);
  });
}
test("native split commands persist after reload and are not overwritten on resave", () => {
  const commands = { a: { before_split: { command: "hard" }, after_split: { command: "controlled" } },
    b: { before_split: { command: "steady" }, after_split: { command: "maximum_effort" } } };
  const saved = wrapped("tt_fast_start", commands);
  const loaded = readSavedStageTactics(JSON.parse(JSON.stringify(saved)), true);
  assert.deepEqual(loaded.individual, commands);
  assert.deepEqual(readSavedStageTactics(wrapped(loaded.teamPlan, loaded.individual), true), loaded);
});
test("native aliases use the same precedence as the TT engine", () => {
  const saved = wrapped("tt_fast_start");
  saved.team_tactic_json.tt_team_tactic_plan = "tt_all_out";
  assert.equal(readSavedStageTactics(saved, true).teamPlan, "tt_fast_start");
  delete saved.team_tactic_json.tt_plan;
  assert.equal(readSavedStageTactics(saved, true).teamPlan, "tt_all_out");
});
test("legacy embedded and column pacing are fallback sources by rider and phase", () => {
  const saved = wrapped("tt_negative_split", {a: {before_split: {command: "hard"}}});
  saved.team_tactic_json.individual_tactics_by_rider = {a: {before_split: {command: "controlled"}, after_split: {command: "steady"}}};
  saved.rider_individual_tactics_json = {a: {after_split: {command: "maximum_effort"}}, b: {before_split: {command: "hard"}}};
  assert.deepEqual(readSavedStageTactics(saved, true).individual, {
    a: {before_split: {command: "hard"}, after_split: {command: "steady"}},
    b: {before_split: {command: "hard"}},
  });
});
test("legacy road aliases match server TT normalization", () => {
  assert.equal(readSavedStageTactics({team_strategy: "balanced"}, true).teamPlan, "tt_balanced_pace");
  assert.equal(readSavedStageTactics({team_strategy: "aggressive"}, true).teamPlan, "tt_all_out");
});
test("road stage ignores TT metadata and preserves ordinary rider commands", () => {
  const saved = wrapped("tt_fast_start", {a: {before_split: {command: "hard"}}});
  saved.team_tactic_json.plan = "gc_protection";
  saved.rider_individual_tactics_json = {a: {phase_1: {command: "protect_leader"}}};
  assert.deepEqual(readSavedStageTactics(saved, false), {
    teamPlan: "gc_protection", individual: saved.rider_individual_tactics_json,
  });
});
test("missing and legacy plan data remain safe", () => {
  assert.deepEqual(readSavedStageTactics(null, true), {teamPlan: undefined, individual: {}});
  assert.deepEqual(readSavedStageTactics({team_strategy: "breakaway"}, false), {teamPlan: "breakaway", individual: {}});
});
