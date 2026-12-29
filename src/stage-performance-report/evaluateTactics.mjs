// Assess only explicit objectives supported by recorded outcomes.
export function evaluateTactics(evidence) {
  const events = Array.isArray(evidence?.events) ? evidence.events : [];
  const commands = Array.isArray(evidence?.commands) ? evidence.commands : [];
  return commands.flatMap(r => (Array.isArray(r.phases) ? r.phases : []).map(p => {
    const event = events.find(e => e.riderId === r.riderId && e.phaseNumber === p.phaseNumber);
    const command = p.resolvedCommand ?? null;
    const base = {riderId:r.riderId,phaseNumber:p.phaseNumber,savedCommand:p.savedCommand ?? null,resolvedCommand:command};
    const assessment = (status,reason) => ({...base,status,reason});
    if (r.eligibleToStart === false) return assessment('not_executed','rider_not_eligible_to_start');
    const attempts = (Array.isArray(evidence?.attackAttempts)?evidence.attackAttempts:[]).filter(a=>a.riderId===r.riderId && a.phaseNumber===p.phaseNumber);
    if (command === 'attack' && attempts.length) {
      const success=attempts.some(a=>a.attackSucceeded===true);
      const failure=attempts.some(a=>a.attackSucceeded===false);
      if (success && failure) return assessment('partially_effective','mixed_attack_outcomes');
      if (success) return assessment('effective','successful_attack_recorded');
      if (attempts.every(a=>a.attackSucceeded===false) && event?.successfulAttack!==true) return assessment('ineffective','recorded_attempts_failed');
    }
    if (command === 'attack' && event?.successfulAttack === true)
      return assessment('effective','successful_attack_recorded');
    // A negative success flag alone cannot distinguish a failed attempt from no attempt.
    if (command === 'attack' && event?.successfulAttack === false)
      return assessment('not_assessable','no_success_recorded_attempt_unknown');
    return assessment('not_assessable','insufficient_outcome_evidence');
  }));
}
