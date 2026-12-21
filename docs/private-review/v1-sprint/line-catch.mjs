// Version I replay only. Never change a classification, group result or validator.
export function lineCatch(source) {
  const marker = "    const finalTransitionRiderIds = eligibleStarterIds"
  const start = source.indexOf(marker)
  const end = source.indexOf('        riderIds: finalTransitionRiderIds,', start)
  const old = source.slice(start,end)
  if (start < 0 || source.lastIndexOf(marker)!==start || end<start || end-start>2200 ||
      !old.includes("checkpointIdSuffix: 'finish-group-transition'") ||
      !old.includes('sortOrder: 990,') || !old.includes('beforeCodes.get(riderId) !== finalCodes.get(riderId)') ||
      !source.includes("checkpointIdSuffix: 'winner-finish',\n    checkpointKind: 'event',\n    phase: 4,\n    kmFromStart: stageDistanceKm,\n    sortOrder: 950,")) {
    throw Error('Unexpected finish timeline')
  }
  return source.slice(0,start)+`    const changesAtLine = eligibleStarterIds
      .filter((id) => beforeCodes.get(id) !== finalCodes.get(id)).sort()
    const lineWinner = eventDefinitions.findIndex((e) => e.checkpointIdSuffix === 'winner-finish')
    // A surviving B group can finish ahead of a caught bridge. Describe only
    // riders whose move into P is supported by both physical snapshots.
    const lineCatch = lineWinner >= 0 && changesAtLine.length > 0 &&
      changesAtLine.every((id) =>
        /^[BF]/.test(beforeCodes.get(id) ?? '') && finalCodes.get(id) === 'P')
    const priorLineCatches = new Set(eventDefinitions
      .filter((e) => e.eventType === 'catch' && e.sortOrder < 949 &&
        Math.abs(e.kmFromStart - stageDistanceKm) <= 0.000001)
      .flatMap((e) => e.riderIds))
    const finalTransitionRiderIds = lineCatch
      ? changesAtLine.filter((id) => !priorLineCatches.has(id))
      : changesAtLine
    if (lineCatch) {
      // The winner checkpoint must inherit the catch, including an already
      // published bridge-caught event, before classification is revealed.
      eventDefinitions[lineWinner] = { ...eventDefinitions[lineWinner], groups: finalGroups }
    }
    if (finalTransitionRiderIds.length > 0) {
      eventDefinitions.push({
        checkpointIdSuffix: 'finish-group-transition',
        checkpointKind: 'event',
        phase: 4,
        kmFromStart: stageDistanceKm,
        sortOrder: lineCatch ? 949 : 990,
        groups: finalGroups,
        energyByRiderId: phase4EnergyByRiderId,
        eventType: lineCatch ? 'catch' : 'group_split',
        title: lineCatch ? 'Front group caught on the line' : 'Final gaps open on the line',
        description: lineCatch
          ? \`The peloton catches \${replayRiderSubject(finalTransitionRiderIds)} at the line.\`
          : \`\${replayRiderSubject(finalTransitionRiderIds)} \${finalTransitionRiderIds.length === 1 ? 'changes' : 'change'} physical finishing group as the final gaps are established.\`,
`+source.slice(end)
}

// Final replay assembly only, AFTER incident resolution and point scoring.
// A phase-3-only reconstruction can briefly resurrect a dropped rider. Omit
// only the logically impossible pair of synthetic frames, never a scored point,
// incident, real bridge, or a transition that lacks proof of prior separation.
export function physicalBridge(source) {
  const marker='  if (!timeline.active || !finalization.active) return timeline\n\n  const commentaryByPointId'
  if(source.split(marker).length!==2)throw Error('Missing final assembly anchor')
  return source.replace(marker,`  if (!timeline.active || !finalization.active) return timeline

  const frames = timeline.checkpoints
  const absent = new Set<number>()
  for (let i=1; i+2<frames.length; i++) {
    const contact=frames[i], merge=frames[i+1]
    if (!contact.checkpointId.includes('|replay|phase-3-front-contact-') ||
        contact.checkpointId.replace('|phase-3-front-contact-', '|phase-3-front-merge-') !== merge.checkpointId ||
        contact.raceProgress.kmFromStart !== merge.raceProgress.kmFromStart ||
        contact.checkpointKind!=='event' || merge.checkpointKind!=='event' ||
        contact.finalResultsVisible || merge.finalResultsVisible) continue
    // Incident lists are cumulative. Preserve any frame that introduces an
    // incident or a point, including one at exactly the contact kilometre.
    const prev=frames[i-1]
    if ([contact,merge].some(row=>row.incidents.length!==prev.incidents.length ||
          row.incidents.some((incident,j)=>incident.incidentId!==prev.incidents[j].incidentId)) ||
        finalization.replayEvents.some(event=>event.kmFromStart>prev.raceProgress.kmFromStart+0.000001 &&
          event.kmFromStart<=merge.raceProgress.kmFromStart+0.000001)) continue
    const a=contact.commentary.find(e=>e.eventType==='bridge_contact')
    const b=merge.commentary.find(e=>e.eventType==='bridge_merge')
    if (!a || !b || !a.physicalLineageId || a.physicalLineageId!==b.physicalLineageId ||
        a.riderIds.length!==1 || b.riderIds.length!==1 || a.riderIds[0]!==b.riderIds[0] ||
        contact.commentary.some(e=>e!==a && !e.commentaryId.endsWith(':physical-group-transition')) ||
        merge.commentary.some(e=>e!==b && !e.commentaryId.endsWith(':physical-group-transition'))) continue
    const id=a.riderIds[0]
    const code=(index:number)=>frames[index].riderStates.find(r=>r.riderId===id)?.displayCode ?? ''
    if (!code(i-1).startsWith('C') || !code(i).startsWith('F') ||
        !code(i+1).startsWith('B') || !code(i+2).startsWith('C')) continue
    const group=contact.groups.find(g=>g.riderIds.includes(id))
    if (!group || group.riderIds.length!==1 || group.physicalLineageId!==a.physicalLineageId) continue
    // Require uninterrupted separation since a documented terrain loss.
    for(let j=i-1; j>=0 && code(j).startsWith('C'); j--){
      if(frames[j].checkpointId.includes('|replay|late-terrain-contact-loss-') &&
          frames[j].commentary.some(e=>e.eventType==='group_split' && e.riderIds.includes(id))){
        absent.add(i)
        absent.add(i+1)
        break
      }
    }
  }
  if(absent.size>0)timeline={
    ...timeline,
    eventCheckpointCount:timeline.eventCheckpointCount-absent.size,
    checkpoints:frames.filter((_,i)=>!absent.has(i)).map((row,checkpointIndex)=>({...row,checkpointIndex})),
  }

  const commentaryByPointId`)
}
