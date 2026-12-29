// Replay-only reconciliation. No sporting result, physical group, timing or
// incident is modified. The strict replay validator must still run afterward.
export function reconcileBridgeIncidentCommentary(timeline, incidents) {
  const priorIncidentIds = new Set();
  const detached = new Map();
  const byId = new Map((incidents ?? []).map(i => [i.incidentId, i]));
  let repaired = 0;
  let previous;
  for (const frame of timeline.checkpoints ?? []) {
    const km = frame.raceProgress?.kmFromStart;
    const groups = frame.groups ?? [];
    const states = new Map((frame.riderStates ?? []).map(s => [s.riderId, s]));
    // A rider who rejoins the lineage loses the detachment proof.
    for (const [key, proof] of detached) {
      if (groups.some(g => g.physicalLineageId === proof.lineage && g.riderIds.includes(proof.rider))) detached.delete(key);
    }
    for (const entry of frame.commentary ?? []) {
      if (entry.eventType !== 'bridge_progress' || !entry.physicalLineageId || !previous || !Number.isFinite(km)) continue;
      const currentGroups = groups.filter(g => g.physicalLineageId === entry.physicalLineageId);
      const previousGroups = (previous.groups ?? []).filter(g => g.physicalLineageId === entry.physicalLineageId);
      if (currentGroups.length !== 1 || previousGroups.length !== 1) continue;
      const group = currentGroups[0], before = previousGroups[0];
      if (group.displayCode !== before.displayCode || !group.riderIds.length) continue;
      const roster = new Set(entry.riderIds ?? []), active = new Set(group.riderIds);
      if (roster.size !== entry.riderIds?.length || active.size !== group.riderIds.length ||
          !group.riderIds.every(id => roster.has(id) && states.get(id)?.displayCode === group.displayCode)) continue;
      const missing = [...roster].filter(id => !active.has(id));
      if (!missing.length) continue;
      // Only remove riders whose earlier explicit incident is in the authoritative
      // incident ledger AND whose current state confirms a distinct incident group.
      if (!missing.every(id => {
        const state = states.get(id);
        const incidentGroups = groups.filter(g => g.riderIds.includes(id));
        if (!state?.displayCode || incidentGroups.length !== 1 ||
            incidentGroups[0].displayCode !== state.displayCode || before.riderIds.includes(id)) return false;
        const key = JSON.stringify([entry.physicalLineageId, id]);
        if (detached.has(key)) return true;
        if (!state.displayCode.startsWith('I')) return false;
        const confirmed = [...priorIncidentIds].some(incidentId => {
          const incident = byId.get(incidentId);
          return incident && incident.sourceDisplayCode === group.displayCode &&
            incident.kmFromStart < km && incident.riderIds?.includes(id);
        });
        if (confirmed) detached.set(key, {lineage:entry.physicalLineageId,rider:id});
        return confirmed;
      })) continue;
      const teamIds = group.riderIds.map(id => states.get(id)?.teamId);
      if (teamIds.some(id => !id)) continue;
      entry.riderIds = [...active].sort();
      entry.teamIds = [...new Set(teamIds)].sort();
      repaired++;
    }
    for (const event of frame.incidents ?? []) {
      if (byId.has(event.incidentId)) priorIncidentIds.add(event.incidentId);
    }
    previous = frame;
  }
  return repaired;
}
