// TEST ONLY. Captured import pins and pure worker helpers from deployed Edge
// version 56, read-only on 2026-12-15. No HTTP handler, secrets, RPC clients,
// production connections, or modifications to the live engine.
/// <reference lib="deno.ns" />
import { runSelectedRaceEngineV1, selectCompleteRaceEngineLaneV1 } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/7bb8cffa1631077d893f60ae0d10bbde3803b751/src/universal-race-engine/runSelectedRaceEngineV1.ts";
import { runRaceEngine as runCorrectedMountainPilotRaceEngine } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/f86091cd650f33c1cacb8e62eb8953bafd4f9f27/src/universal-race-engine/runMountainExperimentalEngineV1.ts";
import { runRaceEngine as runCorrectedFlatBaselineRaceEngine } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/f86091cd650f33c1cacb8e62eb8953bafd4f9f27/src/universal-race-engine/runRaceEngineDirectWorkerPointCrossingV1.ts";
import { runRaceEngine as runBreakawayPilotRaceEngine } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/f86091cd650f33c1cacb8e62eb8953bafd4f9f27/src/universal-race-engine/runBreakawayExperimentalEngineV1.ts";
import { isBreakawayOfficialPilotStageV1 } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/726682eaf58385c4d60a9b664d2b9696b8cfc1a0/src/universal-race-engine/breakawayOfficialPilotV1.ts";
import { MOUNTAIN_ENGINE_OCTOBER_PILOT_STAGE_IDS_V1, isMountainEnginePilotStageV1 } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/7bb8cffa1631077d893f60ae0d10bbde3803b751/src/universal-race-engine/mountainEnginePilotV1.ts";
import {
  classifyUniversalReplaySynchronizationForPublication,
  isUniversalPhase78IssueNonBlocking,
  type UniversalRaceEngineResult,
} from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/878aa8ae0db95d97fa5385513d2c1394e3a791a2/src/universal-race-engine/runRaceEngine.ts";
import {
  buildScenarioProductionUniversalRaceEngineInput as buildProductionUniversalRaceEngineInput,
  getRoadScenarioAuditV1,
  type ScenarioProductionUniversalRaceSources as ProductionUniversalRaceSources,
} from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/878aa8ae0db95d97fa5385513d2c1394e3a791a2/src/universal-race-engine/buildProductionRaceInputScenarioV1.ts";
import { buildProductionUniversalRaceOutput } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/878aa8ae0db95d97fa5385513d2c1394e3a791a2/src/universal-race-engine/buildProductionRaceOutput.ts";

// Accepted V5.2 is kept as the emergency sporting fallback only. It is used
// only after a failed/orphaned primary attempt or at the mandatory T-15 deadline.
import { runRaceEngine as runFallbackRaceEngine } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/f86091cd650f33c1cacb8e62eb8953bafd4f9f27/src/universal-race-engine/runRaceEngineRunnerFallbackPointCrossingV1.ts";
import { buildProductionUniversalRaceEngineInput as buildFallbackProductionUniversalRaceEngineInput } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/90fc6ce06197f4537b6088d30252b60025f39253/src/universal-race-engine/buildProductionRaceInput.ts";
import { buildProductionUniversalRaceOutput as buildFallbackProductionUniversalRaceOutput } from "https://raw.githubusercontent.com/bracko87/ProPeloton-Manager/90fc6ce06197f4537b6088d30252b60025f39253/src/universal-race-engine/buildProductionRaceOutput.ts";


type JsonObject = Record<string, unknown>;
function object(value: unknown): JsonObject {
  return value && typeof value === "object" && !Array.isArray(value) ? value as JsonObject : {};
}

function rows(value: unknown): JsonObject[] {
  return Array.isArray(value) ? value.map(object) : [];
}

function firstObject(value: unknown): JsonObject {
  return Array.isArray(value) ? object(value[0]) : object(value);
}

function finiteNumber(value: unknown, fallback = 0): number {
  const numeric = Number(value);
  return Number.isFinite(numeric) ? numeric : fallback;
}

function buildSources(
  payloadValue: unknown,
  simulationRunId: string,
  preStageStandings: unknown,
  scenarioHistory: readonly JsonObject[] = [],
): ProductionUniversalRaceSources {
  const payload = object(payloadValue);
  const race = object(payload.race);
  const stage = object(payload.stage);
  const stageId = typeof stage.id === "string" ? stage.id : "";
  const raceId = typeof race.id === "string" ? race.id : "";
  if (!stageId || !raceId) throw new Error("Claim payload is missing race/stage identity.");
  return {
    race: race as ProductionUniversalRaceSources["race"],
    stage: stage as ProductionUniversalRaceSources["stage"],
    profile: firstObject(payload.profile) as ProductionUniversalRaceSources["profile"],
    stagePoints: rows(payload.stage_points) as unknown as ProductionUniversalRaceSources["stagePoints"],
    participantTeams: rows(payload.participant_teams) as unknown as ProductionUniversalRaceSources["participantTeams"],
    participantRiders: rows(payload.participant_riders) as unknown as ProductionUniversalRaceSources["participantRiders"],
    riderInputRows: rows(payload.rider_inputs) as unknown as ProductionUniversalRaceSources["riderInputRows"],
    phaseCommandRows: rows(payload.phase_commands) as unknown as ProductionUniversalRaceSources["phaseCommandRows"],
    lockedPlanRows: rows(payload.locked_plans ?? payload.stage_plans) as unknown as ProductionUniversalRaceSources["lockedPlanRows"],
    preStageLeaders: payload.pre_stage_leaders,
    preStageStandings,
    phase9Payload: firstObject(payload.phase9_inputs) as ProductionUniversalRaceSources["phase9Payload"],
    scenarioHistory: scenarioHistory as unknown as ProductionUniversalRaceSources["scenarioHistory"],
    deterministicSeed: `universal-production:${raceId}:${stageId}:${simulationRunId}`,
  };
}

function applyAtomicIntermediatePointReplayPublication(
  input: ReturnType<typeof buildProductionUniversalRaceEngineInput>,
  result: UniversalRaceEngineResult,
): UniversalRaceEngineResult {
  const checkpoints = result.replayTimeline?.checkpoints ?? [];
  if (!Array.isArray(checkpoints) || checkpoints.length === 0) return result;

  const distanceKm = Math.max(0, finiteNumber(input.stage.distanceKm));
  const winnerTimeSeconds = finiteNumber(result.finishResolution?.classification?.[0]?.officialTimeSeconds);
  if (!(distanceKm > 0) || !(winnerTimeSeconds > 0)) return result;

  const averageWinnerSpeedKmPerSecond = distanceKm / winnerTimeSeconds;
  const guardedCheckpoints = checkpoints.map((checkpoint) => {
    const checkpointRecord = checkpoint as unknown as JsonObject;
    const progress = object(checkpointRecord.raceProgress);
    const leaderKm = finiteNumber(progress.kmFromStart, -1);
    const riderStates = rows(checkpointRecord.riderStates);
    const intermediateResults = rows(checkpointRecord.intermediateResults);

    if (leaderKm < 0 || intermediateResults.length === 0) return checkpoint;

    const riderGapSeconds = new Map<string, number>();
    riderStates.forEach((state) => {
      const riderId = typeof state.riderId === "string" ? state.riderId : "";
      if (!riderId) return;
      riderGapSeconds.set(riderId, Math.max(0, finiteNumber(state.gapSeconds)));
    });

    const visibleIntermediateResults = intermediateResults.filter((event) => {
      const pointKm = finiteNumber(event.kmFromStart, -1);
      if (pointKm < 0) return true;
      const awardScorers = rows(event.rankings).filter((ranking) =>
        finiteNumber(ranking.pointsAwarded) > 0 || finiteNumber(ranking.bonusSecondsAwarded) > 0
      );
      if (awardScorers.length === 0) return true;
      return awardScorers.every((ranking) => {
        const riderId = typeof ranking.riderId === "string" ? ranking.riderId : "";
        const gapSeconds = riderGapSeconds.get(riderId);
        if (!riderId || gapSeconds === undefined) return false;
        const estimatedRiderKm = leaderKm - gapSeconds * averageWinnerSpeedKmPerSecond;
        return estimatedRiderKm + 0.000001 >= pointKm;
      });
    });

    if (visibleIntermediateResults.length === intermediateResults.length) return checkpoint;
    return { ...checkpoint, intermediateResults: visibleIntermediateResults } as typeof checkpoint;
  });

  return { ...result, replayTimeline: { ...result.replayTimeline, checkpoints: guardedCheckpoints } };
}

function addFinishRankCompatibilityAlias<T>(output: T): T {
  const outputRecord = object(output);
  const universalResult = object(outputRecord.universalResult);
  const finishResolution = object(universalResult.finishResolution);
  const classification = rows(finishResolution.classification);
  if (classification.length === 0) return output;

  const normalizedClassification = classification.map((row) => {
    if (row.finishRank !== undefined && row.finishRank !== null) return row;
    const rank = Number(row.rank);
    return Number.isFinite(rank) ? { ...row, finishRank: rank } : row;
  });

  return {
    ...outputRecord,
    universalResult: {
      ...universalResult,
      finishResolution: { ...finishResolution, classification: normalizedClassification },
    },
  } as T;
}

function buildProductionOutputWithReplayProgressGuarantee(input: ReturnType<typeof buildProductionUniversalRaceEngineInput>, result: UniversalRaceEngineResult) {
  const replayPolicy = classifyUniversalReplaySynchronizationForPublication(result.replaySynchronization);
  if (result.replaySynchronization.synchronized && replayPolicy.nonBlockingIssues.length === 0 && replayPolicy.blockingIssues.length === 0) {
    return buildProductionUniversalRaceOutput(input, result);
  }

  // Replay synchronization is presentation/diagnostic quality. It may degrade,
  // but it must not erase an otherwise valid sporting result.
  const builderResult: UniversalRaceEngineResult = {
    ...result,
    replaySynchronization: { ...result.replaySynchronization, synchronized: true },
    postStageUpdate: {
      ...result.postStageUpdate,
      persistenceContract: { ...result.postStageUpdate.persistenceContract, sourceReplaySynchronized: true },
    },
    phase78Acceptance: {
      ...result.phase78Acceptance,
      passed: true,
      issues: result.phase78Acceptance.issues.filter((issue) => !isUniversalPhase78IssueNonBlocking(issue)),
      invariants: result.phase78Acceptance.invariants.map((invariant) =>
        isUniversalPhase78IssueNonBlocking(invariant.key) ? { ...invariant, passed: true } : invariant
      ),
      phase7: { ...result.phase78Acceptance.phase7, replaySynchronized: true },
    },
  };
  const built = buildProductionUniversalRaceOutput(input, builderResult);
  return {
    ...built,
    universalResult: result,
    applicationManifest: { ...built.applicationManifest, validation: { ...built.applicationManifest.validation, replaySynchronized: false } },
    verification: {
      ...built.verification,
      replayQuality: "degraded",
      degradedReplayIssues: [...replayPolicy.blockingIssues, ...replayPolicy.nonBlockingIssues],
      officialResultsUnchanged: true,
      rawReplaySynchronized: false,
    },
  } as typeof built;
}

const source = JSON.parse(await Deno.readTextFile("/tmp/registration-v2-engine-input.json"));
const sources = buildSources({
  race: {...source.race, start_date:"2000-04-20"},
  stage: {...source.stage, stage_date:"2000-04-20"},
  profile:source.profile, stage_points:source.stagePoints,
  participant_teams:source.participantTeams, participant_riders:source.participantRiders,
  rider_inputs:source.riderInputRows, phase_commands:source.phaseCommandRows,
  locked_plans:source.lockedPlanRows, phase9_inputs:{}, pre_stage_leaders:[]
}, "registration-v2-official-worker-fixture", [], []);
const expected = new Set(source.participantRiders.map((r: any) => r.rider_id));
function assert(condition: unknown, label: string) {
  if (!condition) throw new Error(label);
  console.log("PASS: " + label);
}
function verifyPackage(input: any, result: any, output: any, label: string) {
  assert(input.teams.length === 5 && input.riders.length === 10, label + ": five teams and ten riders");
  assert(input.riders.every((r: any) => expected.has(r.riderId)), label + ": exact finalized roster");
  assert(result.finishResolution.complete === true, label + ": race finished");
  assert(output.publication.stageResults.length === 10 && output.publication.stageResults.every((r: any) => expected.has(r.riderId)), label + ": official result roster");
  assert(output.applicationManifest.readyForApplication === true && output.applicationManifest.persistenceApplied === false, label + ": valid unapplied persistence manifest");
}
const input = buildProductionUniversalRaceEngineInput(sources);
assert(selectCompleteRaceEngineLaneV1(input.stage) === "baseline_universal", "actual production flat-stage routing selected");
assert(!isBreakawayOfficialPilotStageV1(input.stage), "synthetic stage is not a special pilot");
const raw = runCorrectedFlatBaselineRaceEngine(input as any);
const result = applyAtomicIntermediatePointReplayPublication(input, raw as any);
const output = addFinishRankCompatibilityAlias(buildProductionOutputWithReplayProgressGuarantee(input, result));
verifyPackage(input, result, output, "deployed direct-worker package");
const fallbackInput = buildFallbackProductionUniversalRaceEngineInput(sources as any);
const fallbackResult = runFallbackRaceEngine(fallbackInput as any);
const fallbackOutput = addFinishRankCompatibilityAlias(buildFallbackProductionUniversalRaceOutput(fallbackInput as any, fallbackResult as any));
verifyPackage(fallbackInput, fallbackResult, fallbackOutput, "deployed emergency fallback package");
// The real SQL publication regression will now consume the actual deployed
// primary package, not the earlier branch-local reference package.
await Deno.writeTextFile("/tmp/registration-v2-worker-output.json", JSON.stringify({input, output})+"\n");
