import test from 'node:test';
import assert from 'node:assert/strict';
import {buildRecommendations} from './buildRecommendations.mjs';
test('energy recommendation links to exact phase evidence',()=>assert.deepEqual(buildRecommendations({phaseEnergy:[{riderId:'r1',phaseNumber:2,totalPhaseEnergyCost:20,baselinePhaseEnergyCost:15}]}),[{code:'review_effort_if_conserving_energy',riderId:'r1',phaseNumber:2,evidence:{extraCost:5}}]));
test('recovery and shortages generate evidence-linked suggestions',()=>assert.deepEqual(buildRecommendations({recovery:[{riderId:'r1',estimatedDaysToFullRecovery:2}],resources:[{shortagePenaltyPoints:3}]}),[{code:'review_recovery_before_next_race',riderId:'r1',evidence:{estimatedDays:2}},{code:'review_resource_shortages',evidence:{shortagePenaltyPoints:3}}]));
test('missing zero and negative evidence do not trigger suggestions',()=>assert.deepEqual(buildRecommendations({phaseEnergy:[{totalPhaseEnergyCost:0,baselinePhaseEnergyCost:1},{totalPhaseEnergyCost:5,baselinePhaseEnergyCost:null}],recovery:[{estimatedDaysToFullRecovery:0}],resources:[{shortagePenaltyPoints:null}]}),[]));
