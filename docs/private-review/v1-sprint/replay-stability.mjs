const edits=[
  {
    "before": "= true &&\n            ((current.liveEnergyPercent <= 5.0001 &&\n              prev",
    "after": "= true &&\n            ((current.energy <= 5.0001 &&\n              prev"
  },
  {
    "before": "      ...correctedBaseCommentary,\n          ...incidentCommentar",
    "after": "      ...correctedBaseCommentary.map(entry => entry.eventType === \"bridge_progress\" && entry.physicalLineageId && entry.riderIds.length > 0 && !groups.some(g => g.physicalLineageId === entry.physicalLineageId && entry.riderIds.some(id => g.riderIds.includes(id))) ? {...entry,eventType:\"race_status\",title:\"Race positions updated\",description:\"The riders continue in their current groups.\",riderIds:[],teamIds:[],physicalLineageId:null,physicalSourceDisplayCode:null,physicalLaunchKm:null,physicalMergeTargetDisplayCode:null} : entry),\n          ...incidentCommentar"
  },
  {
    "before": "derIds = Array.from(\n              new Set([\n                ...previousBreakawayRiderIds,\n                ...directOpeningAttackAdditio",
    "after": "derIds = Array.from(\n              new Set([\n                ...expectedBreakawayRiderIds,\n                ...directOpeningAttackAdditio"
  }
];
export function replayStability(source){for(const {before,after} of edits){if(source.split(before).length!==2)throw Error("Replay stability anchor mismatch");source=source.replace(before,()=>after)}return source}
