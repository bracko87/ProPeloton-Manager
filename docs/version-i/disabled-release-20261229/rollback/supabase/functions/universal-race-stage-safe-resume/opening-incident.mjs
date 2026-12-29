// Step 10, immediately before replay validation. Never change physical race data.
export function reconcileOpening(timeline, incidents) {
  const frames = timeline?.checkpoints
  if (!Array.isArray(frames) || !Array.isArray(incidents)) return false
  const forms = frames.filter(f => f.commentary?.some(c => c.eventType === 'breakaway_formation'))
  if (forms.length !== 1) return false
  const current = forms[0], i = frames.indexOf(current)
  const attack = frames[i-1], next = frames[i+1]
  if (!attack || !next || ![attack,current,next].every(f=>f.phase===1 && f.checkpointKind==='event' &&
      Array.isArray(f.groups) && Array.isArray(f.commentary) && Number.isFinite(f.raceProgress?.kmFromStart))) return false
  const km = current.raceProgress.kmFromStart, launch = next.raceProgress.kmFromStart
  if (attack.raceProgress.kmFromStart !== km || launch<=km || launch-km>1 ||
      current.commentary.length!==1 || attack.commentary.length!==1) return false
  const form=current.commentary[0], attempt=attack.commentary[0]
  const rider=form.riderIds?.[0]
  const solo=(e,id)=>!!id && e.riderIds?.length===1 && e.riderIds[0]===id
  const success=e=>e.eventType==='attack' && e.title==='Attack succeeds'
  if (!solo(form,rider) || !success(attempt) || !solo(attempt,rider) ||
      !form.commentaryId?.endsWith('|opening-breakaway-formed|commentary')) return false
  const isBreak=g=>g.displayCode?.startsWith('B')
  if (frames.slice(0,i+1).some(f=>!Array.isArray(f.groups)||f.groups.some(isBreak))) return false
  const behind=f=>f.groups.filter(g=>g.riderIds?.includes(rider)).length===1 &&
    f.groups.some(g=>g.physicalPosition==='behind_peloton' && g.groupCode==='dropped_group' && g.riderIds.includes(rider))
  if (![attack,current,next].every(behind)) return false
  if (!incidents.some(e=>Number.isFinite(e.kmFromStart) && e.kmFromStart<km &&
      e.riderConsequences?.some(c=>c.riderId===rider && c.movedToLaterGroup===true &&
        c.statusImpact==='finished' && Number.isFinite(c.actualRejoinKm) && c.actualRejoinKm>launch))) return false
  const breaks=next.groups.filter(isBreak), moves=next.commentary.filter(success)
  const leader=breaks[0]?.riderIds?.[0], move=moves[0]
  if (breaks.length!==1 || breaks[0].displayCode!=='B1' || breaks[0].groupCode!=='breakaway' ||
      breaks[0].physicalPosition!=='ahead_of_peloton' || !solo(breaks[0],leader) || leader===rider ||
      moves.length!==1 || !solo(move,leader) || move.teamIds?.length!==1 ||
      next.groups.filter(g=>g.riderIds?.includes(leader)).length!==1 ||
      !next.commentary.some(e=>e.eventType==='group_split' && solo(e,leader))) return false
  const id=move.commentaryId+':formation'
  if (!move.commentaryId || frames.some(f=>f.commentary?.some(e=>e.commentaryId===id))) return false
  const rejoin=frames.findIndex((f,j)=>j>i+1 && f.groups?.some(g=>isBreak(g) && g.riderIds?.includes(rider)))
  if (rejoin<0 || !frames.slice(i+2,rejoin).every(behind)) return false
  const back=frames[rejoin], returned=back.commentary?.filter(c=>c.eventType==='group_merge' && solo(c,rider))
  if (back.phase!==1 || returned?.length!==1 || !incidents.some(e=>e.kmFromStart<km &&
      e.riderConsequences?.some(c=>c.riderId===rider && c.movedToLaterGroup===true &&
        c.statusImpact==='finished' && Number.isFinite(c.actualRejoinKm) &&
        Math.abs(c.actualRejoinKm-back.raceProgress.kmFromStart)<1e-6))) return false
  back.commentary=back.commentary.map(c=>c!==returned[0]?c:{...c,
    description:'The rider reaches the breakaway after chasing back from the incident.'})
  attack.commentary=[{...attempt,eventType:'race_status',title:'Chasing after an incident',
    description:'The rider is still behind the peloton after an incident.'}]
  current.commentary=[{...form,eventType:'race_status',title:'Peloton still leads',
    description:'The opening breakaway has yet to form.'}]
  next.commentary=[...next.commentary,{...form,commentaryId:id,riderIds:[leader],teamIds:[...move.teamIds],
    title:'Opening breakaway',description:'The first rider gets clear of the peloton.'}]
  return true
}
