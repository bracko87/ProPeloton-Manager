// The TT RPC stores native choices alongside road-safe legacy placeholders.
// Keep read precedence aligned with race_engine_get_time_trial_rider_inputs_v1.
/** @param {unknown} value @returns {Record<string, unknown>} */
function record(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? /** @type {Record<string, unknown>} */ (value)
    : {};
}

/**
 * @param {Record<string, unknown> | null | undefined} plan
 * @param {boolean} isTimeTrial
 */
export function readSavedStageTactics(plan, isTimeTrial) {
  const tactic = record(plan?.team_tactic_json);
  const individual = record(plan?.rider_individual_tactics_json);

  if (!isTimeTrial) {
    return { teamPlan: tactic.plan ?? plan?.team_strategy, individual };
  }

  // The legacy "plan" column is intentionally balanced even when a native
  // TT plan is Fast Start, Negative Split or All-out.
  const teamPlan =
    tactic.tt_plan ?? tactic.tt_team_tactic_plan ?? tactic.plan ?? plan?.team_strategy;
  const legacyEmbedded = record(tactic.individual_tactics_by_rider);
  const nativeEmbedded = record(tactic.tt_individual_tactics_by_rider);
  /** @type {Record<string, unknown>} */
  const restored = {};
  for (const riderId of new Set([
    ...Object.keys(individual),
    ...Object.keys(legacyEmbedded),
    ...Object.keys(nativeEmbedded),
  ])) {
    restored[riderId] = {
      ...record(individual[riderId]),
      ...record(legacyEmbedded[riderId]),
      ...record(nativeEmbedded[riderId]),
    };
  }
  return {
    teamPlan:
      teamPlan === "balanced" ? "tt_balanced_pace" :
      teamPlan === "aggressive" ? "tt_all_out" : teamPlan,
    individual: restored,
  };
}
