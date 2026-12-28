// Phase 10 can separate the planned solo attacker before their attack.
// Narrate only the observed physical move. Never edit groups or sporting data.
type Entry = { eventType: string; commentaryId: string; title: string; description: string; riderIds: string[]; teamIds: string[] };
type Frame = {
  groups: {displayCode: string; physicalPosition: string; riderIds: string[]}[];
  commentary: Entry[];
  raceProgress: { kmFromStart: number };
};
type Incidents = { incidents: {kmFromStart: number; riderConsequences: {
  riderId: string; movedToLaterGroup: boolean; actualRejoinKm: number | null
}[]}[] };

export function reconcileOpening(timeline: {checkpoints: Frame[]}, incidents: Incidents): boolean {
  const frames = timeline.checkpoints;
  const formations = frames.flatMap((f, i) => f.commentary
    .filter(c => c.eventType === "breakaway_formation").map(c => ({i, c})));
  if (formations.length !== 1) return false;
  const [{i, c}] = formations;
  const front = (f: Frame) => f.groups.filter(g => g.displayCode.startsWith("B"));
  if (i < 1 || c.riderIds.length !== 1 || frames.slice(0,i+1).some(f => front(f).length)) return false;
  const id = c.riderIds[0];
  const km = (f: Frame) => f.raceProgress.kmFromStart;
  const behind = (f: Frame) => f.groups.some(g =>
    g.physicalPosition === "behind_peloton" && g.riderIds.includes(id));
  const previous = frames[i-1];
  const solo = (e: Entry, rider: string) => e.riderIds.length === 1 && e.riderIds[0] === rider;
  const successful = (e: Entry) => e.eventType === "attack" &&
    (e.title === "Attack succeeds" || e.title === "Reactive counterattack succeeds");
  const attack = previous.commentary.find(e => successful(e) && solo(e,id));
  if (!attack || km(previous) !== km(frames[i]) || !behind(previous)) return false;
  const incident = incidents.incidents.find(x => x.kmFromStart <= km(previous) &&
    x.riderConsequences.some(r => r.riderId === id && r.movedToLaterGroup &&
      r.actualRejoinKm != null && r.actualRejoinKm > km(previous)));
  if (!incident) return false;
  const rejoinKm = incident.riderConsequences.find(r => r.riderId === id)?.actualRejoinKm;
  if (rejoinKm == null) return false;
  const end = frames.findIndex((f,j) => j > i && Math.abs(km(f)-rejoinKm) < 1e-6 &&
    f.commentary.some(e => e.eventType === "group_merge" && solo(e,id)) &&
    front(f).some(g => g.riderIds.includes(id)));
  if (end < 0 || !frames.slice(i,end).every(behind)) return false;
  const first = frames.slice(i+1,end).find(f => front(f).length);
  if (!first || front(first).length !== 1) return false;
  const [group] = front(first);
  if (group.physicalPosition !== "ahead_of_peloton" || group.riderIds.length !== 1) return false;
  const leader = first.commentary.find(e => successful(e) && solo(e,group.riderIds[0]));
  if (!leader || leader.teamIds.length !== 1 || leader.riderIds[0] === id) return false;

  first.commentary.push({...c, description: "One rider gets clear of the peloton.",
    riderIds: [...leader.riderIds], teamIds: [...leader.teamIds]});
  Object.assign(attack, {eventType:"race_status", title:"Chasing back",
    description:"The rider is chasing behind the peloton after an incident."});
  Object.assign(c, {commentaryId:c.commentaryId+"-chase", eventType:"race_status",
    title:"The chase continues", description:"The rider remains behind the peloton."});
  for (const f of frames.slice(i+1,end)) {
    const ids = front(f).flatMap(g => g.riderIds);
    for (const e of f.commentary) {
      if (e.eventType !== "race_status" || !e.riderIds.includes(id) ||
          !e.description.includes("breakaway") || !ids.length ||
          e.riderIds.length !== ids.length+1 || !ids.every(x => e.riderIds.includes(x))) continue;
      Object.assign(e, {riderIds:[...ids], teamIds:[], title:"Race update",
        description:"The breakaway remains ahead of the peloton."});
    }
  }
  for (const e of frames[end].commentary) {
    if (e.eventType === "group_merge" && solo(e,id)) e.description =
      "The rider joins the front group after recovering from the incident.";
  }
  return true;
}
