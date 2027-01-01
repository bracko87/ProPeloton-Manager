import {extractTeamEvidence} from './extractTeamEvidence.mjs';
import {evaluateTactics} from './evaluateTactics.mjs';
import {analyzePhaseEnergy} from './analyzePhaseEnergy.mjs';
import {analyzeRaceObjectives} from './analyzeRaceObjectives.mjs';
import {buildRecommendations} from './buildRecommendations.mjs';
import {prioritizeRecommendations} from './prioritizeRecommendations.mjs';
// Internal assembler only; caller must authenticate and select official run.
export function buildTeamReport(input){
 return assembleTeamEvidenceReport(extractTeamEvidence(input));
}
// Internal evidence-only assembly, shared with the compact projection prototype.
export function assembleTeamEvidenceReport(evidence){
 return {reportVersion:1,teamId:evidence.teamId,engine:evidence.engine,coverage:evidence.coverage,results:evidence.results,commands:evidence.commands,tactics:evaluateTactics(evidence),energy:analyzePhaseEnergy(evidence),objectives:analyzeRaceObjectives(evidence),recovery:evidence.recovery,resources:evidence.resources,suitability:evidence.suitability,incidents:evidence.incidents,incidentEvidenceAvailable:evidence.incidentEvidenceAvailable,recommendations:prioritizeRecommendations(buildRecommendations(evidence))};
}

